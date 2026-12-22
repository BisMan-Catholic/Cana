package com.bismancatholic.cana

import android.app.Application
import android.content.Context
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.bismancatholic.cana.core.CanaCloud
import com.bismancatholic.cana.core.CannotEditDay
import com.bismancatholic.cana.core.ChartData
import com.bismancatholic.cana.core.CloudError
import com.bismancatholic.cana.core.CloudKitClient
import com.bismancatholic.cana.core.CloudKitConfig
import com.bismancatholic.cana.core.CloudSnapshot
import com.bismancatholic.cana.core.DayEntry
import com.bismancatholic.cana.core.DemoCharts
import com.bismancatholic.cana.core.WebAuthCallback
import com.bismancatholic.cana.core.recordKey
import com.bismancatholic.cana.data.SecureStore
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import java.time.LocalDate

/** What the app shows. */
sealed interface UiState {
    /** This build has no CloudKit API token or callback URL. */
    data object NotConfigured : UiState
    data class SignedOut(val message: String? = null) : UiState
    data object Working : UiState
    /** Apple's sign-in page is open. */
    data class SigningIn(val url: String) : UiState
    /** [openDay], when set, opens that day's details (the Play screenshots use it). */
    data class Charts(
        val snapshot: CloudSnapshot,
        val chart: ChartData?,
        val refreshing: Boolean = false,
        val message: String? = null,
        val openDay: LocalDate? = null,
    ) : UiState
    data class Failed(val message: String) : UiState
}

/** The screens the Google Play screenshots show, each with made-up charts. */
enum class StoreScene { CHART, DAY, TEMPERATURE, SIGN_IN }

class AppModel(application: Application) : AndroidViewModel(application) {
    /** True while the Play screenshots show made-up charts: nothing then reads, writes or signs in to iCloud. */
    private var demo = false
    private val prefs = application.getSharedPreferences("settings", Context.MODE_PRIVATE)
    private val configured = BuildConfig.CLOUDKIT_API_TOKEN.isNotBlank() && BuildConfig.CLOUDKIT_CALLBACK_URL.isNotBlank()
    private val client = CloudKitClient(
        CloudKitConfig(
            containerId = BuildConfig.CLOUDKIT_CONTAINER,
            environment = BuildConfig.CLOUDKIT_ENVIRONMENT,
            apiToken = BuildConfig.CLOUDKIT_API_TOKEN,
            writesAllowed = BuildConfig.CHARTING,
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

    /**
     * Whether this build can chart days (debug builds, writing to iCloud's Development data only).
     * Never with the Play screenshots' made-up charts, which show the app as release builds are.
     */
    val canChart: Boolean get() = !demo && BuildConfig.CHARTING && BuildConfig.CLOUDKIT_ENVIRONMENT == "development"

    /** The address Apple's sign-in page sends the browser back to, with the token on it. */
    val callbackUrl: String = BuildConfig.CLOUDKIT_CALLBACK_URL

    init {
        if (configured && client.isSignedIn) refresh()
    }

    /**
     * Shows one of the Play screenshot screens with the made-up charts in DemoCharts. Debug builds
     * only (MainActivity checks); from then on this model never touches iCloud.
     */
    fun showStoreScene(scene: StoreScene) {
        demo = true
        val today = LocalDate.now()
        val snapshot = DemoCharts.snapshot(today)
        _state.value = when (scene) {
            StoreScene.CHART -> UiState.Charts(snapshot, snapshot.charts[0])
            // The current cycle's Peak day.
            StoreScene.DAY -> UiState.Charts(snapshot, snapshot.charts[0], openDay = DemoCharts.currentStart(today).plusDays(13))
            StoreScene.TEMPERATURE -> UiState.Charts(snapshot, snapshot.charts[1])
            StoreScene.SIGN_IN -> UiState.SignedOut()
        }
    }

    fun signIn() {
        if (demo) return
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

    /** Reloads every chart from iCloud. [notice], when given, is shown over the reloaded chart. */
    fun refresh(notice: String? = null) {
        if (demo) return
        val current = _state.value
        _state.value = if (current is UiState.Charts) current.copy(refreshing = true, message = null) else UiState.Working
        viewModelScope.launch {
            _state.value = try {
                val snapshot = cloud.load()
                UiState.Charts(snapshot, snapshot.pick(prefs.getString(KEY_CHART, null)), message = notice)
            } catch (e: CloudError.SignInNeeded) {
                UiState.SignedOut("Your iCloud sign-in ended. Sign in again to see your chart.")
            } catch (e: CloudError) {
                if (current is UiState.Charts) current.copy(refreshing = false, message = message(e)) else UiState.Failed(message(e))
            }
        }
    }

    /**
     * Saves a day to iCloud, then reloads the chart. [onDone] gets null when the editor can close
     * (saved, or the day changed elsewhere and the chart reloaded to show it), or what to tell the
     * person when it didn't save.
     */
    fun saveDay(chart: ChartData, entry: DayEntry, startsCycle: Boolean, onDone: (String?) -> Unit) {
        if (!canChart) {
            onDone("This build can't chart.")
            return
        }
        val current = _state.value as? UiState.Charts
        viewModelScope.launch {
            val role = current?.snapshot?.userRecordName?.let(chart.info::role)
            try {
                cloud.saveDay(chart, entry, startsCycle, role)
                onDone(null)
                refresh()
            } catch (e: CannotEditDay) {
                onDone(e.message ?: "This day can't be changed here.")
            } catch (e: CloudError.SignInNeeded) {
                onDone(null)
                _state.value = UiState.SignedOut("Your iCloud sign-in ended. Sign in again, then chart the day again.")
            } catch (e: CloudError.Server) {
                when (e.code) {
                    // Someone changed the day or its cycle start since the chart loaded: show theirs.
                    "CONFLICT", "EXISTS" -> {
                        onDone(null)
                        refresh(notice = "That day changed on another device, so it wasn't saved. Here's the latest; chart it again if it needs changing.")
                    }
                    "ACCESS_DENIED", "PERMISSION_DENIED" -> onDone("This chart is shared with you to view only, so it can't be changed here.")
                    else -> onDone(message(e))
                }
            } catch (e: CloudError) {
                onDone(message(e))
            }
        }
    }

    fun selectChart(chart: ChartData) {
        if (!demo) prefs.edit().putString(KEY_CHART, chart.info.recordKey).apply()
        val current = _state.value as? UiState.Charts ?: return
        _state.value = current.copy(chart = chart)
    }

    fun signOut() {
        if (demo) {
            _state.value = UiState.SignedOut()
            return
        }
        client.signOut()
        prefs.edit().remove(KEY_CHART).apply()
        _state.value = UiState.SignedOut()
    }

    private fun message(e: CloudError): String = when (e) {
        is CloudError.Network -> "Couldn't reach iCloud. Check your connection and try again."
        is CloudError.SignInNeeded -> "Sign in to iCloud to see your chart."
        is CloudError.WritesNotAllowed -> "This build can't change your chart."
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
