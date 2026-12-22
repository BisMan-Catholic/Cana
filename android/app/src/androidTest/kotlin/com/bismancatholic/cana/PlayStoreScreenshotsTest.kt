package com.bismancatholic.cana

import android.content.Context
import android.content.Intent
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.By
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.Until
import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Takes the Google Play screenshots with the made-up charts in DemoCharts (never iCloud). The
 * Google Play assets workflow runs it on phone, tablet and foldable emulators through
 * scripts/capture_play_store_screenshots.sh, which pulls the files it writes.
 */
@RunWith(AndroidJUnit4::class)
class PlayStoreScreenshotsTest {
    @Test
    fun captureListingScreens() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val context = instrumentation.targetContext
        val device = UiDevice.getInstance(instrumentation)
        val intent = Intent(context, MainActivity::class.java)
            .putExtra(MainActivity.EXTRA_STORE_SCENE, StoreScene.CHART.name)

        ActivityScenario.launch<MainActivity>(intent).use { scenario ->
            listOf(
                Triple(StoreScene.CHART, "01-chart.png", "Cycle day 18"),
                Triple(StoreScene.DAY, "02-day.png", "Peak day"),
                Triple(StoreScene.TEMPERATURE, "03-temperature.png", "Temperature (°F)"),
                Triple(StoreScene.SIGN_IN, "04-sign-in.png", "Sign in with Apple Account"),
            ).forEachIndexed { index, (scene, filename, expectedText) ->
                if (index > 0) scenario.onActivity { it.showStoreScene(scene) }
                assertTrue(
                    "$expectedText didn't appear for $scene.",
                    // The emulator has only just booted, so the first screen can be slow.
                    device.wait(Until.hasObject(By.textContains(expectedText)), if (index == 0) 30_000 else 10_000),
                )
                // Let the day sheet finish sliding up.
                device.waitForIdle()
                Thread.sleep(1_000)
                capture(device, context, filename)
            }
        }
    }

    private fun capture(device: UiDevice, context: Context, filename: String) {
        val directory = File(requireNotNull(context.getExternalFilesDir(null)), "play-store-screenshots")
        assertTrue("Could not create screenshot directory.", directory.mkdirs() || directory.isDirectory)
        val screenshot = File(directory, filename)
        assertTrue("Could not capture $filename.", device.takeScreenshot(screenshot))
        assertTrue("$filename was empty.", screenshot.length() > 0)
    }
}
