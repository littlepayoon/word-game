package com.littlepayoon.wordgame;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.content.res.ColorStateList;
import android.graphics.Bitmap;
import android.graphics.Insets;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.view.Gravity;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.webkit.JavascriptInterface;
import android.webkit.RenderProcessGoneDetail;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceError;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.window.OnBackInvokedDispatcher;

/** เปิดหน้าเกมบนเว็บเต็มจอ แก้เกมบนเว็บแล้วแอปได้ของใหม่เลยโดยไม่ต้องอัปโหลดแอปใหม่ */
public class MainActivity extends Activity {
    private static final Uri HOME = Uri.parse(BuildConfig.START_URL);

    // WebView ไม่มี navigator.share ให้ปุ่มชวนเพื่อนของเกมใช้ จึงต่อไปหาเมนูแชร์ของเครื่อง
    private static final String SHARE_JS =
            "if(!navigator.share)navigator.share=async d=>AndroidShare.share([d.text,d.url].filter(Boolean).join(' '))";

    // ปุ่มย้อนกลับ: กดปุ่ม "กลับ" หรือ "ออก" ของเกมให้ (ปุ่มออกต้องกดซ้ำเพื่อยืนยันอยู่แล้ว)
    private static final String BACK_JS =
            "(()=>{const b=document.querySelector('#back,#leave');if(!b)return false;b.click();return true})()";

    private FrameLayout root;
    private WebView web;
    private View offline;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        root = new FrameLayout(this);
        root.setBackgroundColor(getColor(R.color.sun));
        root.setOnApplyWindowInsetsListener((v, in) -> {
            if (Build.VERSION.SDK_INT >= 30) {
                Insets i = in.getInsets(WindowInsets.Type.systemBars()
                        | WindowInsets.Type.displayCutout() | WindowInsets.Type.ime());
                v.setPadding(i.left, i.top, i.right, i.bottom);
                return WindowInsets.CONSUMED;
            }
            v.setPadding(in.getSystemWindowInsetLeft(), in.getSystemWindowInsetTop(),
                    in.getSystemWindowInsetRight(), in.getSystemWindowInsetBottom());
            return in.consumeSystemWindowInsets();
        });
        if (Build.VERSION.SDK_INT >= 30) getWindow().setDecorFitsSystemWindows(false);
        setContentView(root);
        if (Build.VERSION.SDK_INT >= 30) { // พื้นเหลือง ใช้ไอคอนแถบสถานะสีเข้ม
            int dark = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS
                    | WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS;
            getWindow().getInsetsController().setSystemBarsAppearance(dark, dark);
        }
        offline = offlineView();
        openGame();
        if (Build.VERSION.SDK_INT >= 33) {
            getOnBackInvokedDispatcher().registerOnBackInvokedCallback(
                    OnBackInvokedDispatcher.PRIORITY_DEFAULT, this::back);
        }
    }

    private void openGame() {
        web = new WebView(this);
        web.setBackgroundColor(getColor(R.color.sun));
        web.setOverScrollMode(View.OVER_SCROLL_NEVER);
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true); // ชื่อผู้เล่น ห้องที่อยู่ และรหัสเครื่องของชาเลนจ์
        s.setAllowFileAccess(false);
        s.setAllowContentAccess(false);
        web.addJavascriptInterface(new Share(), "AndroidShare");
        web.setWebChromeClient(new WebChromeClient());
        web.setWebViewClient(new Client());
        root.addView(web, 0);
        web.loadUrl(BuildConfig.START_URL);
    }

    private View offlineView() {
        int p = (int) (24 * getResources().getDisplayMetrics().density);
        LinearLayout box = new LinearLayout(this);
        box.setOrientation(LinearLayout.VERTICAL);
        box.setGravity(Gravity.CENTER);
        box.setPadding(p, p, p, p);
        box.setBackgroundColor(getColor(R.color.sun));
        TextView t = new TextView(this);
        t.setText(R.string.offline);
        t.setTextSize(20);
        t.setTextColor(getColor(R.color.ink));
        t.setGravity(Gravity.CENTER);
        t.setPadding(0, 0, 0, p);
        Button b = new Button(this);
        b.setText(R.string.retry);
        b.setTextSize(18);
        b.setTextColor(getColor(android.R.color.white));
        b.setBackgroundTintList(ColorStateList.valueOf(getColor(R.color.ink)));
        b.setOnClickListener(v -> web.loadUrl(BuildConfig.START_URL));
        box.addView(t);
        box.addView(b, new LinearLayout.LayoutParams(-2, -2));
        box.setVisibility(View.GONE);
        root.addView(box);
        return box;
    }

    private void back() {
        if (offline.getVisibility() == View.VISIBLE) {
            moveTaskToBack(true);
            return;
        }
        web.evaluateJavascript(BACK_JS, r -> {
            if (!"true".equals(r)) {
                if (web.canGoBack()) web.goBack();
                else moveTaskToBack(true);
            }
        });
    }

    @Override
    @SuppressLint("GestureBackNavigation") // Android 13 ขึ้นไปใช้ callback ใน onCreate
    public void onBackPressed() { // Android 12 ลงไป
        back();
    }

    @Override
    protected void onPause() {
        web.onPause();
        super.onPause();
    }

    @Override
    protected void onResume() {
        super.onResume();
        web.onResume();
    }

    @Override
    protected void onDestroy() {
        root.removeAllViews();
        web.destroy();
        super.onDestroy();
    }

    private class Share {
        @JavascriptInterface
        public void share(String text) {
            Intent i = new Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text);
            startActivity(Intent.createChooser(i, null));
        }
    }

    private class Client extends WebViewClient {
        private boolean failed;

        @Override
        public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) {
            Uri u = r.getUrl();
            if (HOME.getScheme().equals(u.getScheme()) && HOME.getAuthority().equals(u.getAuthority())
                    && u.getPath() != null && u.getPath().startsWith(HOME.getPath())) return false;
            try { // ลิงก์นอกเกม เช่นเพจเฟซบุ๊ก เปิดในแอปหรือเบราว์เซอร์ของเครื่อง
                startActivity(new Intent(Intent.ACTION_VIEW, u));
            } catch (ActivityNotFoundException ignored) { }
            return true;
        }

        @Override
        public void onPageStarted(WebView v, String url, Bitmap icon) {
            failed = false;
        }

        @Override
        public void onReceivedError(WebView v, WebResourceRequest r, WebResourceError e) {
            if (!r.isForMainFrame()) return;
            failed = true;
            offline.setVisibility(View.VISIBLE);
        }

        @Override
        public void onPageFinished(WebView v, String url) {
            if (failed) return;
            offline.setVisibility(View.GONE);
            v.evaluateJavascript(SHARE_JS, null);
        }

        @Override
        public boolean onRenderProcessGone(WebView v, RenderProcessGoneDetail d) {
            root.removeView(v); // เครื่องแรมน้อยอาจปิดหน้าเว็บ เปิดใหม่แทนที่แอปจะเด้ง
            v.destroy();
            openGame();
            return true;
        }
    }
}
