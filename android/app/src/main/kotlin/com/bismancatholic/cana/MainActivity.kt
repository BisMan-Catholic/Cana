package com.bismancatholic.cana

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import com.bismancatholic.cana.ui.CanaApp

class MainActivity : ComponentActivity() {
    private val model: AppModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        intent.getStringExtra(EXTRA_STORE_SCENE)?.let { name ->
            StoreScene.entries.firstOrNull { it.name == name }?.let(::showStoreScene)
        }
        setContent { CanaApp(model) }
    }

    /** Shows a Play screenshot screen with made-up charts (PlayStoreScreenshotsTest). Debug builds only. */
    fun showStoreScene(scene: StoreScene) {
        if (BuildConfig.DEBUG) model.showStoreScene(scene)
    }

    companion object {
        const val EXTRA_STORE_SCENE = "com.bismancatholic.cana.STORE_SCENE"
    }
}
