#!/bin/bash
# Gera o projeto Android "Kirby GBA" inteiro (app Kotlin + núcleo mGBA via LibretroDroid)
set -e

P=app/src/main
K=$P/java/com/kirbyport
mkdir -p "$K" "$P/jniLibs/arm64-v8a"

# ---------- Núcleo mGBA (libretro) ----------
curl -L -o /tmp/mgba.zip "https://buildbot.libretro.com/nightly/android/latest/arm64-v8a/mgba_libretro_android.so.zip"
unzip -o /tmp/mgba.zip -d /tmp/mgba
cp /tmp/mgba/mgba_libretro_android.so "$P/jniLibs/arm64-v8a/libmgba_libretro_android.so"

# ---------- Chave fixa (permite atualizar sem desinstalar) ----------
mkdir -p ~/.android
if [ ! -f ~/.android/debug.keystore ]; then
  keytool -genkeypair -keystore ~/.android/debug.keystore -storepass android -keypass android \
    -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 36500 -dname "CN=KirbyPort"
fi

# ---------- Gradle ----------
cat > settings.gradle <<'EOF'
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
        maven { url 'https://jitpack.io' }
    }
}
rootProject.name = "KirbyPort"
include ':app'
EOF

cat > build.gradle <<'EOF'
plugins {
    id 'com.android.application' version '8.2.2' apply false
    id 'org.jetbrains.kotlin.android' version '1.9.22' apply false
}
EOF

cat > gradle.properties <<'EOF'
org.gradle.jvmargs=-Xmx3g
android.useAndroidX=true
android.nonTransitiveRClass=true
EOF

cat > app/build.gradle <<'EOF'
plugins {
    id 'com.android.application'
    id 'org.jetbrains.kotlin.android'
}

def runNumber = Integer.parseInt(System.getenv("GITHUB_RUN_NUMBER") ?: "1")

android {
    namespace 'com.kirbyport'
    compileSdk 34

    defaultConfig {
        applicationId "com.kirbyport"
        minSdk 21
        targetSdk 34
        versionCode = runNumber
        versionName = "1.0." + runNumber
        ndk { abiFilters 'arm64-v8a' }
    }

    signingConfigs {
        release {
            storeFile file(System.getProperty("user.home") + "/.android/debug.keystore")
            storePassword "android"
            keyAlias "androiddebugkey"
            keyPassword "android"
        }
    }

    buildTypes {
        release {
            minifyEnabled false
            signingConfig signingConfigs.release
        }
    }

    packagingOptions {
        jniLibs { useLegacyPackaging = true }
    }

    compileOptions {
        sourceCompatibility JavaVersion.VERSION_17
        targetCompatibility JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = '17' }
}

dependencies {
    implementation 'androidx.appcompat:appcompat:1.6.1'
    implementation 'androidx.lifecycle:lifecycle-runtime-ktx:2.6.2'
    implementation 'org.jetbrains.kotlinx:kotlinx-coroutines-android:1.7.3'
    implementation 'com.github.Swordfish90:LibretroDroid:0.13.0'
}
EOF

# ---------- Manifest ----------
cat > $P/AndroidManifest.xml <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

    <application
        android:label="Kirby GBA"
        android:extractNativeLibs="true"
        android:theme="@style/Theme.AppCompat.NoActionBar">

        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:screenOrientation="portrait">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>

        <activity
            android:name=".GameActivity"
            android:exported="false"
            android:screenOrientation="sensorLandscape"
            android:configChanges="orientation|screenSize|keyboardHidden|keyboard" />
    </application>
</manifest>
EOF

# ---------- Menu inicial ----------
cat > $K/MainActivity.kt <<'EOF'
package com.kirbyport

import android.content.Intent
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Bundle
import android.view.Gravity
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AppCompatActivity
import java.io.File
import kotlin.concurrent.thread

class MainActivity : AppCompatActivity() {

    private lateinit var status: TextView
    private lateinit var play: Button

    private val picker = registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) importRom(uri)
    }

    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()

    private fun pill(color: Int) = GradientDrawable().apply {
        setColor(color)
        cornerRadius = dp(28).toFloat()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(dp(28), dp(28), dp(28), dp(28))
            background = GradientDrawable(
                GradientDrawable.Orientation.TOP_BOTTOM,
                intArrayOf(Color.parseColor("#FF8FC7"), Color.parseColor("#6A3FA0"))
            )
        }

        val title = TextView(this).apply {
            text = "Kirby &\nThe Amazing Mirror"
            textSize = 30f
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            setTypeface(typeface, android.graphics.Typeface.BOLD)
        }

        status = TextView(this).apply {
            textSize = 15f
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            setPadding(0, dp(24), 0, dp(24))
        }

        val pick = Button(this).apply {
            text = "Escolher ROM (.gba)"
            setTextColor(Color.parseColor("#6A3FA0"))
            background = pill(Color.WHITE)
            setOnClickListener { picker.launch(arrayOf("*/*")) }
        }

        play = Button(this).apply {
            text = "JOGAR"
            textSize = 20f
            setTextColor(Color.WHITE)
            background = pill(Color.parseColor("#FF3D7F"))
            setOnClickListener {
                startActivity(Intent(this@MainActivity, GameActivity::class.java))
            }
        }

        val lp = LinearLayout.LayoutParams(dp(280), dp(60)).apply { topMargin = dp(12) }
        root.addView(title)
        root.addView(status)
        root.addView(pick, lp)
        root.addView(play, lp)
        setContentView(root)
    }

    override fun onResume() {
        super.onResume()
        refresh()
    }

    private fun romFile() = File(filesDir, "rom.gba")

    private fun refresh() {
        val ok = romFile().exists() && romFile().length() > 0
        play.isEnabled = ok
        play.alpha = if (ok) 1f else 0.4f
        status.text = if (ok) "ROM carregada: " + (getSharedPreferences("k", 0).getString("nome", "rom.gba"))
        else "Nenhuma ROM carregada.\nToque em \"Escolher ROM\" e selecione o arquivo .gba"
    }

    private fun importRom(uri: Uri) {
        status.text = "Copiando ROM..."
        thread {
            try {
                contentResolver.openInputStream(uri)!!.use { input ->
                    romFile().outputStream().use { out -> input.copyTo(out) }
                }
                val nome = contentResolver.query(uri, null, null, null, null)?.use { c ->
                    val i = c.getColumnIndex(android.provider.OpenableColumns.DISPLAY_NAME)
                    if (c.moveToFirst() && i >= 0) c.getString(i) else null
                } ?: "rom.gba"
                getSharedPreferences("k", 0).edit().putString("nome", nome).apply()
                runOnUiThread { refresh() }
            } catch (e: Exception) {
                runOnUiThread {
                    Toast.makeText(this, "Erro ao copiar: " + e.message, Toast.LENGTH_LONG).show()
                    refresh()
                }
            }
        }
    }
}
EOF

# ---------- Controles na tela ----------
cat > $K/TouchOverlay.kt <<'EOF'
package com.kirbyport

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.View
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.min

class TouchOverlay(
    context: Context,
    private val onKey: (String, Boolean) -> Unit,
    private val onDpad: (Int, Int) -> Unit,
    private val onFast: () -> Unit
) : View(context) {

    private class Btn(val id: String, val label: String, val cx: Float, val cy: Float,
                      val rw: Float, val rh: Float, val round: Boolean)

    private val prefs = context.getSharedPreferences("k", 0)
    private var useStick = prefs.getBoolean("analog", false)

    private val btns = mutableListOf<Btn>()
    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private val line = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
    private val txt = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE; textAlign = Paint.Align.CENTER; typeface = Typeface.DEFAULT_BOLD
    }

    private var u = 1f
    private var dcx = 0f
    private var dcy = 0f
    private var dr = 0f
    private var dx = 0
    private var dy = 0
    private var tx = 0f   // posição do polegar do analógico (relativa ao centro)
    private var ty = 0f
    private val down = HashSet<String>()

    override fun onSizeChanged(w: Int, h: Int, ow: Int, oh: Int) {
        u = h / 100f
        dcx = u * 26; dcy = h - u * 34; dr = u * 21
        btns.clear()
        btns += Btn("A", "A", w - u * 13, h - u * 44, u * 11, u * 11, true)
        btns += Btn("B", "B", w - u * 35, h - u * 27, u * 11, u * 11, true)
        btns += Btn("L", "L", u * 17, u * 9, u * 15, u * 7, false)
        btns += Btn("R", "R", w - u * 17, u * 9, u * 15, u * 7, false)
        btns += Btn("SELECT", "SELECT", w / 2f - u * 15, h - u * 8, u * 12, u * 5, false)
        btns += Btn("START", "START", w / 2f + u * 15, h - u * 8, u * 12, u * 5, false)
        btns += Btn("MODE", "", w / 2f - u * 13, u * 9, u * 12, u * 6, false)
        btns += Btn("FF", "2x >>", w / 2f + u * 13, u * 9, u * 12, u * 6, false)
        txt.textSize = u * 5.2f
        line.strokeWidth = u * 0.5f
    }

    private fun hit(b: Btn, x: Float, y: Float): Boolean =
        if (b.round) hypot(x - b.cx, y - b.cy) <= b.rw * 1.25f
        else abs(x - b.cx) <= b.rw * 1.1f && abs(y - b.cy) <= b.rh * 1.4f

    override fun onTouchEvent(e: MotionEvent): Boolean {
        val up = e.actionMasked == MotionEvent.ACTION_UP || e.actionMasked == MotionEvent.ACTION_CANCEL
        val now = HashSet<String>()
        var nx = 0
        var ny = 0
        var stickActive = false
        var sx = 0f
        var sy = 0f

        if (!up) {
            for (i in 0 until e.pointerCount) {
                if (e.actionMasked == MotionEvent.ACTION_POINTER_UP && i == e.actionIndex) continue
                val x = e.getX(i)
                val y = e.getY(i)
                val ddx = x - dcx
                val ddy = y - dcy
                val dist = hypot(ddx, ddy)

                if (useStick) {
                    if (dist <= dr * 2.2f) {
                        stickActive = true
                        val m = min(dist, dr)
                        val ux = if (dist > 0) ddx / dist else 0f
                        val uy = if (dist > 0) ddy / dist else 0f
                        sx = ux * m; sy = uy * m
                        if (dist > dr * 0.3f) {
                            if (ux > 0.38f) nx = 1 else if (ux < -0.38f) nx = -1
                            if (uy > 0.38f) ny = 1 else if (uy < -0.38f) ny = -1
                        }
                    }
                } else if (dist <= dr * 1.6f) {
                    val dead = dr * 0.28f
                    if (ddx > dead) nx = 1 else if (ddx < -dead) nx = -1
                    if (ddy > dead) ny = 1 else if (ddy < -dead) ny = -1
                }
                for (b in btns) if (hit(b, x, y)) now += b.id
            }
        }

        for (id in now) if (id !in down) {
            performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
            when (id) {
                "FF" -> onFast()
                "MODE" -> {
                    useStick = !useStick
                    prefs.edit().putBoolean("analog", useStick).apply()
                    nx = 0; ny = 0
                }
                else -> onKey(id, true)
            }
        }
        for (id in down) if (id !in now && id != "FF" && id != "MODE") onKey(id, false)
        down.clear()
        down.addAll(now)

        tx = sx; ty = sy
        if (!stickActive) { tx = 0f; ty = 0f }

        if (nx != dx || ny != dy) {
            if ((nx != 0 || ny != 0) && dx == 0 && dy == 0)
                performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
            dx = nx; dy = ny
            onDpad(dx, dy)
        }
        invalidate()
        return true
    }

    private fun colors(id: String, on: Boolean): Pair<Int, Int> = when (id) {
        "A" -> if (on) Pair(Color.argb(240, 255, 140, 160), Color.argb(240, 220, 50, 85))
               else Pair(Color.argb(215, 255, 100, 130), Color.argb(215, 190, 30, 70))
        "B" -> if (on) Pair(Color.argb(240, 255, 235, 140), Color.argb(240, 235, 160, 30))
               else Pair(Color.argb(215, 255, 205, 90), Color.argb(215, 215, 140, 20))
        else -> if (on) Pair(Color.argb(240, 255, 130, 180), Color.argb(240, 200, 60, 120))
                else Pair(Color.argb(205, 170, 180, 205), Color.argb(205, 70, 78, 105))
    }

    private fun drawBtn(c: Canvas, b: Btn) {
        val on = b.id in down
        val k = if (on) 0.93f else 1f
        val (c1, c2) = colors(b.id, on)
        if (b.round) {
            val r = b.rw * k
            fill.shader = null
            fill.color = Color.argb(90, 0, 0, 0)
            c.drawCircle(b.cx, b.cy + u * 1.1f, r, fill)
            fill.shader = RadialGradient(b.cx - r * 0.3f, b.cy - r * 0.35f, r * 1.4f, c1, c2, Shader.TileMode.CLAMP)
            c.drawCircle(b.cx, b.cy, r, fill)
            fill.shader = null
            line.color = Color.argb(200, 255, 255, 255)
            c.drawCircle(b.cx, b.cy, r, line)
            txt.textSize = u * 6.5f
            c.drawText(b.label, b.cx, b.cy + txt.textSize * 0.35f, txt)
        } else {
            val rw = b.rw * k
            val rh = b.rh * k
            val r = RectF(b.cx - rw, b.cy - rh, b.cx + rw, b.cy + rh)
            fill.shader = null
            fill.color = Color.argb(80, 0, 0, 0)
            c.drawRoundRect(RectF(r.left, r.top + u, r.right, r.bottom + u), rh, rh, fill)
            fill.shader = LinearGradient(0f, r.top, 0f, r.bottom, c1, c2, Shader.TileMode.CLAMP)
            c.drawRoundRect(r, rh, rh, fill)
            fill.shader = null
            line.color = Color.argb(170, 255, 255, 255)
            c.drawRoundRect(r, rh, rh, line)
            val label = if (b.id == "MODE") (if (useStick) "ANALÓGICO" else "D-PAD") else b.label
            txt.textSize = if (b.id == "L" || b.id == "R") u * 5.5f else u * 3.3f
            c.drawText(label, b.cx, b.cy + txt.textSize * 0.35f, txt)
        }
        txt.textSize = u * 5.2f
    }

    private fun drawDpad(c: Canvas) {
        // base
        fill.shader = null
        fill.color = Color.argb(55, 255, 255, 255)
        c.drawCircle(dcx, dcy, dr * 1.25f, fill)
        line.color = Color.argb(120, 255, 255, 255)
        c.drawCircle(dcx, dcy, dr * 1.25f, line)

        val t = dr * 0.34f   // meia espessura
        val l = dr * 1.0f    // meio comprimento
        fill.shader = LinearGradient(dcx - l, dcy - l, dcx + l, dcy + l,
            Color.argb(215, 175, 185, 210), Color.argb(215, 70, 78, 105), Shader.TileMode.CLAMP)
        c.drawRoundRect(RectF(dcx - l, dcy - t, dcx + l, dcy + t), t * 0.6f, t * 0.6f, fill)
        c.drawRoundRect(RectF(dcx - t, dcy - l, dcx + t, dcy + l), t * 0.6f, t * 0.6f, fill)
        fill.shader = null

        // setas e destaque
        val hi = Color.argb(235, 255, 70, 130)
        val lo = Color.argb(150, 255, 255, 255)
        fun arrow(ax: Float, ay: Float, ddx: Float, ddy: Float, active: Boolean) {
            fill.color = if (active) hi else lo
            if (active) c.drawCircle(ax, ay, t * 0.95f, fill.also { it.color = Color.argb(120, 255, 70, 130) })
            fill.color = if (active) Color.WHITE else lo
            val p = Path()
            val s = t * 0.5f
            if (ddx != 0f) {
                p.moveTo(ax + ddx * s, ay); p.lineTo(ax - ddx * s, ay - s); p.lineTo(ax - ddx * s, ay + s)
            } else {
                p.moveTo(ax, ay + ddy * s); p.lineTo(ax - s, ay - ddy * s); p.lineTo(ax + s, ay - ddy * s)
            }
            p.close()
            c.drawPath(p, fill)
        }
        val o = l * 0.68f
        arrow(dcx - o, dcy, -1f, 0f, dx < 0)
        arrow(dcx + o, dcy, 1f, 0f, dx > 0)
        arrow(dcx, dcy - o, 0f, -1f, dy < 0)
        arrow(dcx, dcy + o, 0f, 1f, dy > 0)
    }

    private fun drawStick(c: Canvas) {
        fill.shader = RadialGradient(dcx, dcy, dr * 1.3f,
            Color.argb(70, 255, 255, 255), Color.argb(35, 255, 255, 255), Shader.TileMode.CLAMP)
        c.drawCircle(dcx, dcy, dr * 1.25f, fill)
        fill.shader = null
        line.color = Color.argb(150, 255, 255, 255)
        c.drawCircle(dcx, dcy, dr * 1.25f, line)
        line.color = Color.argb(70, 255, 255, 255)
        c.drawCircle(dcx, dcy, dr * 0.7f, line)

        val px = dcx + tx * 0.95f
        val py = dcy + ty * 0.95f
        val r = dr * 0.55f
        val active = dx != 0 || dy != 0
        fill.color = Color.argb(90, 0, 0, 0)
        c.drawCircle(px, py + u * 1.2f, r, fill)
        val c1 = if (active) Color.argb(240, 255, 130, 175) else Color.argb(225, 190, 198, 222)
        val c2 = if (active) Color.argb(240, 210, 45, 105) else Color.argb(225, 70, 78, 105)
        fill.shader = RadialGradient(px - r * 0.3f, py - r * 0.35f, r * 1.4f, c1, c2, Shader.TileMode.CLAMP)
        c.drawCircle(px, py, r, fill)
        fill.shader = null
        line.color = Color.argb(200, 255, 255, 255)
        c.drawCircle(px, py, r, line)
        line.color = Color.argb(90, 255, 255, 255)
        c.drawCircle(px, py, r * 0.55f, line)
    }

    override fun onDraw(c: Canvas) {
        if (useStick) drawStick(c) else drawDpad(c)
        for (b in btns) drawBtn(c, b)
    }
}
EOF

# ---------- Tela do jogo ----------
cat > $K/GameActivity.kt <<'EOF'
package com.kirbyport

import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.KeyEvent
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.Toast
import androidx.appcompat.app.AppCompatActivity
import com.swordfish.libretrodroid.GLRetroView
import com.swordfish.libretrodroid.GLRetroViewData
import kotlinx.coroutines.DelicateCoroutinesApi
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.GlobalScope
import kotlinx.coroutines.launch
import java.io.File

class GameActivity : AppCompatActivity() {

    private lateinit var retroView: GLRetroView
    private lateinit var sramFile: File
    private var fast = false
    private val handler = Handler(Looper.getMainLooper())
    private val autoSave = object : Runnable {
        override fun run() {
            saveSram()
            handler.postDelayed(this, 30000)
        }
    }

    // Mapeamento: o LibretroDroid usa o layout "físico" (BUTTON_A = sul = B do GBA)
    private fun keyFor(id: String): Int = when (id) {
        "A" -> KeyEvent.KEYCODE_BUTTON_B
        "B" -> KeyEvent.KEYCODE_BUTTON_A
        "L" -> KeyEvent.KEYCODE_BUTTON_L1
        "R" -> KeyEvent.KEYCODE_BUTTON_R1
        "START" -> KeyEvent.KEYCODE_BUTTON_START
        else -> KeyEvent.KEYCODE_BUTTON_SELECT
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)

        val rom = File(filesDir, "rom.gba")
        if (!rom.exists()) {
            Toast.makeText(this, "ROM não encontrada", Toast.LENGTH_LONG).show()
            finish()
            return
        }
        sramFile = File(filesDir, "kirby.srm")

        val data = GLRetroViewData(this).apply {
            coreFilePath = applicationInfo.nativeLibraryDir + "/libmgba_libretro_android.so"
            gameFilePath = rom.absolutePath
            systemDirectory = File(filesDir, "system").apply { mkdirs() }.absolutePath
            savesDirectory = File(filesDir, "saves").apply { mkdirs() }.absolutePath
            if (sramFile.exists()) saveRAMState = sramFile.readBytes()
        }

        retroView = GLRetroView(this, data)
        lifecycle.addObserver(retroView)

        val overlay = TouchOverlay(
            this,
            onKey = { id, pressed ->
                retroView.sendKeyEvent(
                    if (pressed) KeyEvent.ACTION_DOWN else KeyEvent.ACTION_UP, keyFor(id), 0
                )
            },
            onDpad = { x, y ->
                retroView.sendMotionEvent(GLRetroView.MOTION_SOURCE_DPAD, x.toFloat(), y.toFloat(), 0)
            },
            onFast = {
                fast = !fast
                retroView.frameSpeed = if (fast) 2 else 1
                Toast.makeText(this, if (fast) "Velocidade 2x" else "Velocidade normal", Toast.LENGTH_SHORT).show()
            }
        )

        val root = FrameLayout(this)
        root.addView(retroView, FrameLayout.LayoutParams(-1, -1))
        root.addView(overlay, FrameLayout.LayoutParams(-1, -1))
        setContentView(root)
    }

    override fun onResume() {
        super.onResume()
        handler.postDelayed(autoSave, 30000)
    }

    override fun onPause() {
        super.onPause()
        handler.removeCallbacks(autoSave)
        saveSram()
    }

    @OptIn(DelicateCoroutinesApi::class)
    private fun saveSram() {
        if (!::retroView.isInitialized) return
        GlobalScope.launch(Dispatchers.IO) {
            try {
                val bytes = retroView.serializeSRAM()
                if (bytes.isNotEmpty()) sramFile.writeBytes(bytes)
            } catch (_: Throwable) {
            }
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility = (View.SYSTEM_UI_FLAG_FULLSCREEN
                    or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                    or View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                    or View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                    or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                    or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION)
        }
    }

    // Controle físico (Bluetooth/USB)
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (::retroView.isInitialized && KeyEvent.isGamepadButton(event.keyCode)) {
            retroView.sendKeyEvent(event.action, event.keyCode, 0)
            return true
        }
        return super.dispatchKeyEvent(event)
    }
}
EOF

echo "Projeto Kirby GBA gerado."
