package com.bismancatholic.cana

import android.app.Application
import android.content.Context
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.bismancatholic.cana.core.CanaCloud
import com.bismancatholic.cana.core.ChartData
import com.bismancatholic.cana.core.CloudError
import com.bismancatholic.cana.core.CloudKitClient
import com.bismancatholic.cana.core.CloudKitConfig
import com.bismancatholic.cana.core.CloudSnapshot
import com.bismancatholic.cana.core.WebAuthCallback
import com.bismancatholic.cana.core.recordKey
import com.bismancatholic.cana.data.SecureStore
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/** What the app shows. */
sealed interface UiState {
    /** This build has no CloudKit API token or callback URL. */
    data object NotConfigured : UiState
    data class SignedOut(val message: String? = null) : UiState
    data object Working : UiState
    /** Apple's sign-in page is open. */
    data class SigningIn(val url: String) : UiState
    data class Charts(val snapshot: CloudSnapshot, val chart: ChartData?, val refreshing: Boolean = false, val message: String? = null) : UiState
    data class Failed(val message: String) : UiState
}

class AppModel(application: Application) : AndroidViewModel(application) {
    private val prefs = application.getSharedPreferences("settings", Context.MODE_PRIVATE)
    private val configured = BuildConfig.CLOUDKIT_API_TOKEN.isNotBlank() && BuildConfig.CLOUDKIT_CALLBACK_URL.isNotBlank()
    private val client = CloudKitClient(
        CloudKitConfig(
            containerId = BuildConfig.CLOUDKIT_CONTAINER,
            environment = BuildConfig.CLOUDKIT_ENVIRONMENT,
            apiToken = BuildConfig.CLOUDKIT_API_TOKEN,
        ),
        SecureStore(application),
    )
    private val cloud = CanaCloud(client)

    private val _state = MutableStateFlow<UiState>(
        when {
            !configured -> UiState.NotConfigured
            client.isSignedIn -> UiState.Working
            else -> UiState.SignedOut()
        },
    )
    val state: StateFlow<UiState> = _state.asStateFlow()

    /** The address Apple's sign-in page sends the browser back to, with the token on it. */
    val callbackUrl: String = BuildConfig.CLOUDKIT_CALLBACK_URL

    init {
        if (configured && client.isSignedIn) refresh()
    }

    fun signIn() {
        _state.value = UiState.Working
        viewModelScope.launch {
            _state.value = try {
                UiState.SigningIn(client.signInUrl())
            } catch (e: CloudError) {
                UiState.SignedOut(message(e))
            }
        }
    }

    /** Called for each address the sign-in page loads; true when it was the callback and sign-in is over. */
    fun onSignInPage(url: String): Boolean {
        // The web view can report the callback twice (as a redirect and as a page start).
        if (_state.value !is UiState.SigningIn) return true
        val token = WebAuthCallback.token(url)
        if (token != null) {
            client.signedIn(token)
            refresh()
            return true
        }
        if (callbackUrl.isNotBlank() && url.startsWith(callbackUrl)) {
            _state.value = UiState.SignedOut("Apple's sign-in page didn't hand back a sign-in. Try again.")
            return true
        }
        return false
    }

    fun cancelSignIn() {
        _state.value = UiState.SignedOut()
    }

    fun refresh() {
        val current = _state.value
        _state.value = if (current is UiState.Charts) current.copy(refreshing = true, message = null) else UiState.Working
        viewModelScope.launch {
            _state.value = try {
                val snapshot = cloud.load()
                UiState.Charts(snapshot, snapshot.pick(prefs.getString(KEY_CHART, null)))
            } catch (e: CloudError.SignInNeeded) {
                UiState.SignedOut("Your iCloud sign-in ended. Sign in again to see your chart.")
            } catch (e: CloudError) {
                if (current is UiState.Charts) current.copy(refreshing = false, message = message(e)) else UiState.Failed(message(e))
            }
        }
    }

    fun selectChart(chart: ChartData) {
        prefs.edit().putString(KEY_CHART, chart.info.recordKey).apply()
        val current = _state.value as? UiState.Charts ?: return
        _state.value = current.copy(chart = chart)
    }

    fun signOut() {
        client.signOut()
        prefs.edit().remove(KEY_CHART).apply()
        _state.value = UiState.SignedOut()
    }

    private fun message(e: CloudError): String = when (e) {
        is CloudError.Network -> "Couldn't reach iCloud. Check your connection and try again."
        is CloudError.SignInNeeded -> "Sign in to iCloud to see your chart."
        is CloudError.Server -> when (e.code) {
            "ACCESS_DENIED", "AUTHENTICATION_FAILED" ->
                "iCloud didn't allow access (${e.code}). If you use Advanced Data Protection, turn on Access iCloud Data on the Web on your iPhone, then try again."
            "THROTTLED", "TRY_AGAIN_LATER", "SERVICE_UNAVAILABLE" -> "iCloud is busy. Try again in a few minutes."
            else -> "iCloud answered with an error (${e.code}${e.reason?.let { ": $it" } ?: ""})."
        }
    }

    private companion object {
        const val KEY_CHART = "activeChart"
    }
}
