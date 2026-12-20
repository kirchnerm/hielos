package de.kirchnerm.hielos

import android.app.Application
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Icon
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.lifecycle.lifecycleScope
import de.kirchnerm.hielos.ui.Brand
import de.kirchnerm.hielos.ui.EisGudeTheme
import de.kirchnerm.hielos.ui.HintsScreen
import de.kirchnerm.hielos.ui.NowScreen
import de.kirchnerm.hielos.ui.QueryScreen
import de.kirchnerm.hielos.widget.WidgetTicker
import kotlinx.coroutines.launch

class HielosApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        Hints.createChannel(this)
        BackgroundRefresh.enqueue(this)
    }
}

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        // Für Screenshots (nur Debug-Build): --es jetzt 2026-12-04T16:50 --ei tab 1
        AppClock.pretend(intent.getStringExtra("jetzt"))
        val startTab = if (BuildConfig.DEBUG) intent.getIntExtra("tab", 0) else 0
        // Zum Ausprobieren (nur Debug-Build): --ez widget true legt das Widget auf den Startbildschirm.
        if (BuildConfig.DEBUG && intent.getBooleanExtra("widget", false)) {
            getSystemService(android.appwidget.AppWidgetManager::class.java).requestPinAppWidget(
                android.content.ComponentName(this, de.kirchnerm.hielos.widget.HielosWidgetReceiver::class.java),
                null,
                null,
            )
        }
        setContent {
            EisGudeTheme { App(startTab) }
        }
    }

    override fun onResume() {
        super.onResume()
        lifecycleScope.launch {
            Hints.reschedule(applicationContext)
            WidgetTicker.schedule(applicationContext)
            ScheduleStore.get(applicationContext).refreshIfNeeded()
        }
    }
}

private data class Tab(val label: String, val icon: Int)

private val tabs = listOf(
    Tab("Jetzt", R.drawable.ic_clock),
    Tab("Abfrage", R.drawable.ic_calendar),
    Tab("Hinweise", R.drawable.ic_bell),
)

@Composable
private fun App(startTab: Int) {
    var tab by rememberSaveable { mutableIntStateOf(startTab.coerceIn(0, tabs.lastIndex)) }
    Scaffold(
        containerColor = Brand.p.ground,
        // Oben keine Insets verbrauchen: Die Tabs setzen den Abstand zur Statusleiste selbst (Screen).
        contentWindowInsets = WindowInsets(0, 0, 0, 0),
        bottomBar = {
            NavigationBar(containerColor = Brand.p.card) {
                tabs.forEachIndexed { index, t ->
                    NavigationBarItem(
                        selected = tab == index,
                        onClick = { tab = index },
                        icon = { Icon(painterResource(t.icon), contentDescription = null) },
                        label = { Text(t.label) },
                        colors = NavigationBarItemDefaults.colors(
                            selectedIconColor = Brand.nacht,
                            indicatorColor = Brand.flutlicht,
                            selectedTextColor = Brand.p.ink,
                            unselectedIconColor = Brand.p.inkSoft,
                            unselectedTextColor = Brand.p.inkSoft,
                        ),
                    )
                }
            }
        },
    ) { padding ->
        Box(Modifier.padding(bottom = padding.calculateBottomPadding()).consumeWindowInsets(padding)) {
            when (tab) {
                0 -> NowScreen()
                1 -> QueryScreen()
                else -> HintsScreen()
            }
        }
    }
}
