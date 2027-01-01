package dev.ogos.anotheriptvplayer

import android.app.Application
import android.content.pm.PackageManager
import io.flutter.FlutterInjector

/**
 * Sur une télé, l'app est dessinée par le moteur Skia. Beaucoup de télés n'ont
 * pas Vulkan, et le nouveau moteur de Flutter y passerait par OpenGL ES, avec
 * des images noires connues sur d'anciens Android (flutter/flutter#160480).
 * Rien ne change sur téléphone.
 */
class LemaireApp : Application() {
    override fun onCreate() {
        super.onCreate()
        if (!packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK)) return
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(this)
        loader.ensureInitializationComplete(this, arrayOf("--enable-impeller=false"))
    }
}
