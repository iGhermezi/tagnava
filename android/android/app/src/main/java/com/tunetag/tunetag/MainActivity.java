package com.tunetag.tunetag;

import android.Manifest;
import android.media.MediaScannerConnection;
import java.util.List;
import android.content.Intent;
import android.net.Uri;
import android.os.Build;
import android.os.Environment;
import android.provider.MediaStore;
import android.provider.Settings;
import android.database.Cursor;
import android.webkit.MimeTypeMap;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

public class MainActivity extends FlutterActivity {
    @Override
    public void configureFlutterEngine(FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);
        new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), "tunetag/storage")
            .setMethodCallHandler((call, result) -> {
                if (call.method.equals("getVersion")) {
                    try {
                        result.success(getPackageManager()
                            .getPackageInfo(getPackageName(), 0).versionName);
                    } catch (Exception e) {
                        result.success(null);
                    }
                } else if (call.method.equals("hasAllFiles")) {
                    result.success(Build.VERSION.SDK_INT < 30
                        || Environment.isExternalStorageManager());
                } else if (call.method.equals("requestAllFiles")) {
                    if (Build.VERSION.SDK_INT >= 30
                        && !Environment.isExternalStorageManager()) {
                        Intent intent = new Intent(
                            Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                            Uri.parse("package:" + getPackageName()));
                        startActivity(intent);
                    }
                    result.success(null);
                } else if (call.method.equals("startService")) {
                    if (Build.VERSION.SDK_INT >= 33) {
                        requestPermissions(
                            new String[]{Manifest.permission.POST_NOTIFICATIONS}, 7);
                    }
                    Intent svc = new Intent(this, TuneTagService.class);
                    svc.putExtra("title", (String) call.argument("title"));
                    svc.putExtra("text", (String) call.argument("text"));
                    svc.putExtra("percent", -1);
                    if (Build.VERSION.SDK_INT >= 26) {
                        startForegroundService(svc);
                    } else {
                        startService(svc);
                    }
                    result.success(null);
                } else if (call.method.equals("updateNotification")) {
                    Intent svc = new Intent(this, TuneTagService.class);
                    svc.putExtra("title", (String) call.argument("title"));
                    svc.putExtra("text", (String) call.argument("text"));
                    Integer pct = call.argument("percent");
                    svc.putExtra("percent", pct == null ? -1 : pct);
                    if (Build.VERSION.SDK_INT >= 26) {
                        startForegroundService(svc);
                    } else {
                        startService(svc);
                    }
                    result.success(null);
                } else if (call.method.equals("stopService")) {
                    stopService(new Intent(this, TuneTagService.class));
                    String doneTitle = call.argument("doneTitle");
                    if (doneTitle != null) {
                        TuneTagService.showDone(this, doneTitle,
                            (String) call.argument("doneText"));
                    }
                    result.success(null);
                } else if (call.method.equals("openUrl")) {
                    try {
                        startActivity(new Intent(Intent.ACTION_VIEW,
                            Uri.parse((String) call.argument("url"))));
                    } catch (Exception ignored) {}
                    result.success(null);
                } else if (call.method.equals("shareText")) {
                    try {
                        Intent send = new Intent(Intent.ACTION_SEND);
                        send.setType("text/plain");
                        send.putExtra(Intent.EXTRA_TEXT,
                            (String) call.argument("text"));
                        startActivity(Intent.createChooser(send, null));
                    } catch (Exception ignored) {}
                    result.success(null);
                } else if (call.method.equals("openFolder")) {
                    // نمایش نتایج: پوشه‌ی آهنگ‌ها در فایل‌منیجر باز می‌شود
                    try {
                        String path = (String) call.argument("path");
                        String rel = path.replaceFirst("^/storage/emulated/0/?", "");
                        Uri uri = Uri.parse(
                            "content://com.android.externalstorage.documents/document/primary%3A"
                            + Uri.encode(rel));
                        Intent intent = new Intent(Intent.ACTION_VIEW);
                        intent.setDataAndType(uri, "vnd.android.document/directory");
                        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                        startActivity(intent);
                    } catch (Exception ignored) {}
                    result.success(null);
                } else if (call.method.equals("openAudio")) {
                    // پخش با پخش‌کننده‌ی سیستم: اول URI مدیااستور،
                    // نشد URI اسناد حافظه‌ی اصلی (مثل openFolder).
                    boolean ok = false;
                    try {
                        String path = (String) call.argument("path");
                        Uri uri = null;
                        try (Cursor c = getContentResolver().query(
                                MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                                new String[]{MediaStore.Audio.Media._ID},
                                MediaStore.Audio.Media.DATA + "=?",
                                new String[]{path}, null)) {
                            if (c != null && c.moveToFirst()) {
                                uri = Uri.withAppendedPath(
                                    MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                                    String.valueOf(c.getLong(0)));
                            }
                        } catch (Exception ignored) {}
                        if (uri == null && path.startsWith("/storage/emulated/0/")) {
                            String rel = path.substring("/storage/emulated/0/".length());
                            uri = Uri.parse(
                                "content://com.android.externalstorage.documents/document/primary%3A"
                                + Uri.encode(rel));
                        }
                        if (uri != null) {
                            String ext = MimeTypeMap.getFileExtensionFromUrl(path);
                            String mime = ext == null ? null
                                : MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext.toLowerCase());
                            Intent intent = new Intent(Intent.ACTION_VIEW);
                            intent.setDataAndType(uri, mime != null ? mime : "audio/*");
                            intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                            startActivity(intent);
                            ok = true;
                        }
                    } catch (Exception ignored) {}
                    result.success(ok);
                } else if (call.method.equals("scanMedia")) {
                    // به اندروید خبر بده فایل‌ها عوض/جابه‌جا شدن تا Samsung Music ببینتشون
                    List<String> paths = call.argument("paths");
                    if (paths != null && !paths.isEmpty()) {
                        MediaScannerConnection.scanFile(
                            this, paths.toArray(new String[0]), null, null);
                    }
                    result.success(null);
                } else {
                    result.notImplemented();
                }
            });
    }
}
