package com.bismancatholic.cana.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.bismancatholic.cana.AppModel
import com.bismancatholic.cana.R
import com.bismancatholic.cana.UiState

@Composable
fun CanaApp(model: AppModel) {
    val state by model.state.collectAsStateWithLifecycle()
    CanaTheme {
        Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
            when (val s = state) {
                UiState.NotConfigured -> Message(
                    title = "iCloud isn't set up in this build",
                    body = "This copy of Cana was built without its iCloud settings, so it can't read your chart.",
                )
                is UiState.SignedOut -> Welcome(s.message, onSignIn = model::signIn)
                UiState.Working -> Busy()
                is UiState.SigningIn -> SignInScreen(
                    url = s.url,
                    onPage = model::onSignInPage,
                    onCancel = model::cancelSignIn,
                )
                is UiState.Charts -> ChartScreen(
                    state = s,
                    openDay = s.openDay,
                    onRefresh = { model.refresh() },
                    onSelect = model::selectChart,
                    canChart = model.canChart,
                    onSaveDay = model::saveDay,
                    onSignOut = {
                        clearWebSignIn()
                        model.signOut()
                    },
                )
                is UiState.Failed -> Message(
                    title = "Couldn't load your chart",
                    body = s.message,
                    action = "Try again" to { model.refresh() },
                    secondary = "Sign out" to {
                        clearWebSignIn()
                        model.signOut()
                    },
                )
            }
        }
    }
}

@Composable
private fun Welcome(message: String?, onSignIn: () -> Unit) {
    Column(
        Modifier.fillMaxSize().safeDrawingPadding().padding(32.dp),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Icon(
            painterResource(R.drawable.ic_launcher_foreground),
            contentDescription = null,
            tint = Color.Unspecified,
            modifier = Modifier.size(140.dp),
        )
        Text("Cana", style = MaterialTheme.typography.headlineLarge)
        Spacer(Modifier.height(8.dp))
        Text(
            "See the chart you keep in Cana on your iPhone, iPad or Mac. Sign in with the Apple Account you use for iCloud there.",
            style = MaterialTheme.typography.bodyLarge,
            textAlign = TextAlign.Center,
        )
        Spacer(Modifier.height(24.dp))
        Button(onClick = onSignIn) { Text("Sign in with Apple Account") }
        if (message != null) {
            Spacer(Modifier.height(16.dp))
            Text(message, color = MaterialTheme.colorScheme.error, textAlign = TextAlign.Center)
        }
        Spacer(Modifier.height(24.dp))
        Text(
            "Apple's own sign-in page opens next. Cana never sees your password. Tick Keep me signed in there to stay signed in for two weeks.",
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center,
        )
    }
}

@Composable
private fun Busy() {
    Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
        CircularProgressIndicator()
        Spacer(Modifier.height(12.dp))
        Text("Reading your chart from iCloud…")
    }
}

@Composable
private fun Message(title: String, body: String, action: Pair<String, () -> Unit>? = null, secondary: Pair<String, () -> Unit>? = null) {
    Column(
        Modifier.fillMaxSize().safeDrawingPadding().padding(32.dp),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(title, style = MaterialTheme.typography.titleLarge, textAlign = TextAlign.Center)
        Spacer(Modifier.height(8.dp))
        Text(body, textAlign = TextAlign.Center)
        action?.let { (label, onClick) ->
            Spacer(Modifier.height(20.dp))
            Button(onClick = onClick) { Text(label) }
        }
        secondary?.let { (label, onClick) -> TextButton(onClick = onClick) { Text(label) } }
    }
}
