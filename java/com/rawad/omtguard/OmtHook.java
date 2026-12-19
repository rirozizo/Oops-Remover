package com.rawad.omtguard;

import android.content.Intent;

import java.lang.reflect.Constructor;
import java.lang.reflect.Method;
import java.io.File;
import java.util.concurrent.atomic.AtomicInteger;

import de.robv.android.xposed.IXposedHookLoadPackage;
import de.robv.android.xposed.XC_MethodHook;
import de.robv.android.xposed.XposedBridge;
import de.robv.android.xposed.XposedHelpers;
import de.robv.android.xposed.callbacks.XC_LoadPackage;

/**
 * Guard hook for the OMT Pay app (com.tedmob.omt).
 *
 * On a rooted/patched device the app's DexGuard anti-tamper reaction launches
 * its "Oops" screen (CallbackActivity) from many call sites shortly after
 * startup (Zendesk init, datatransport service, etc.) instead of the home UI.
 * This module suppresses that CallbackActivity launch, so the app proceeds
 * normally.
 *
 * Escape hatch: if the file /data/local/tmp/omtguard_allow exists the launch
 * is no longer blocked (handy for debugging).
 */
public class OmtHook implements IXposedHookLoadPackage {

    private static final String TAG = "OmtGuard";
    private static final String TARGET = "com.tedmob.omt";
    private static final String ALLOW_FILE = "/data/local/tmp/omtguard_allow";

    private static final AtomicInteger STACKS_LOGGED = new AtomicInteger(0);

    private static void log(String s) {
        XposedBridge.log(TAG + ": " + s);
    }

    private static String stack() {
        try {
            return android.util.Log.getStackTraceString(new Throwable("here"));
        } catch (Throwable t) {
            return "no stack: " + t;
        }
    }

    private static boolean blockEnabled() {
        try {
            return !new File(ALLOW_FILE).exists();
        } catch (Throwable t) {
            return true;
        }
    }

    private static boolean isCallbackIntent(Intent i) {
        try {
            if (i == null) return false;
            if (i.getComponent() != null && i.getComponent().getClassName() != null) {
                if (i.getComponent().getClassName().contains("CallbackActivity")) return true;
            }
            String s = String.valueOf(i);
            return s.contains("CallbackActivity");
        } catch (Throwable t) {
            return false;
        }
    }

    @Override
    public void handleLoadPackage(XC_LoadPackage.LoadPackageParam lp) throws Throwable {
        if (!TARGET.equals(lp.packageName)) {
            return;
        }
        log("loaded into " + lp.packageName + " proc=" + lp.processName
                + " block=" + blockEnabled());

        // ContextImpl.startActivity -- block the "Oops" activity launch
        try {
            Class<?> ci = XposedHelpers.findClass("android.app.ContextImpl", lp.classLoader);
            int n = 0;
            for (Method m : ci.getDeclaredMethods()) {
                if (!"startActivity".equals(m.getName())) continue;
                final Class<?>[] pt = m.getParameterTypes();
                if (pt.length == 0 || !Intent.class.isAssignableFrom(pt[0])) continue;
                XposedBridge.hookMethod(m, new XC_MethodHook() {
                    @Override
                    protected void beforeHookedMethod(MethodHookParam param) {
                        try {
                            Object a = param.args.length > 0 ? param.args[0] : null;
                            if (a instanceof Intent && isCallbackIntent((Intent) a)) {
                                if (blockEnabled()) {
                                    param.setResult(null);
                                    int c = STACKS_LOGGED.incrementAndGet();
                                    if (c <= 3) {
                                        log("blocked CallbackActivity start (#" + c + ") -- STACK:\n" + stack());
                                    } else {
                                        log("blocked CallbackActivity start (#" + c + ")");
                                    }
                                } else {
                                    log("ALLOW file present -> CallbackActivity start NOT blocked");
                                }
                            }
                        } catch (Throwable t) {
                            log("startActivity hook err " + t);
                        }
                    }
                });
                n++;
            }
            log("ContextImpl.startActivity hooked overloads=" + n);
        } catch (Throwable t) {
            log("ContextImpl hook failed: " + t);
        }
    }
}
