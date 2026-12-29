package org.lineageos.x9display;

import android.app.Activity;
import android.app.AlertDialog;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.os.Handler;
import android.os.SystemClock;
import android.view.Gravity;
import android.view.View;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.TextView;
import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

public final class DisplayActivity extends Activity {
    private final ExecutorService io = Executors.newSingleThreadExecutor();
    private final Handler ui = new Handler();
    private final Map<String,String> modes = new LinkedHashMap<>();
    private LinearLayout menu;
    private TextView summary, hint;
    private boolean active, busy;
    private Runnable revert;
    private AlertDialog confirm;
    private static final int WHITE = 0xfff0f5ff, MUTED = 0xffafbdd2, BLUE = 0xff76dcff;

    private int dp(int n) { return Math.round(n * getResources().getDisplayMetrics().density); }

    private TextView text(String label, int size, int color) {
        TextView v = new TextView(this);
        v.setText(label);
        v.setTextSize(size);
        v.setTextColor(color);
        v.setPadding(0, dp(4), 0, dp(4));
        menu.addView(v);
        return v;
    }

    @Override public void onCreate(Bundle saved) {
        super.onCreate(saved);
        menu = new LinearLayout(this);
        menu.setOrientation(LinearLayout.VERTICAL);
        menu.setGravity(Gravity.CENTER_VERTICAL);
        menu.setBackgroundColor(0xff101927);
        menu.setPadding(dp(80), dp(20), dp(80), dp(20));
        setContentView(menu);
        text("X9    /    DEVICE PREFERENCES", 13, BLUE);
        text("HDMI display", 30, WHITE);
        summary = text("Checking HDMI output…", 16, MUTED);
    }

    @Override public void onResume() {
        super.onResume();
        active = true;
        if (!busy) refresh(null);
    }

    @Override public void onPause() {
        active = false;
        if (revert != null) revert.run();
        super.onPause();
    }

    @Override public void onDestroy() {
        if (!busy) io.shutdown();
        super.onDestroy();
    }

    private static String run(String... args) throws Exception {
        String[] cmd = new String[args.length + 1];
        cmd[0] = "/vendor/bin/dispconfig";
        System.arraycopy(args, 0, cmd, 1, args.length);
        Process proc = new ProcessBuilder(cmd).redirectErrorStream(true).start();
        StringBuilder result = new StringBuilder();
        try (BufferedReader reader = new BufferedReader(new InputStreamReader(proc.getInputStream()))) {
            String line;
            while ((line = reader.readLine()) != null) result.append(line).append('\n');
        }
        if (proc.waitFor() != 0) throw new IllegalStateException("Display service unavailable");
        return result.toString();
    }

    private static String field(String s, String regex) {
        Matcher m = Pattern.compile(regex).matcher(s);
        return m.find() ? m.group(1) : "";
    }

    private void refresh(String notice) {
        io.execute(() -> {
            try {
                String dump = run("-d").split("Block 0|[+] Device \\[1\\]")[0];
                String supported = run("-p");
                if (!dump.contains("Name: hdmi") || !dump.contains("Connected(1)"))
                    throw new IllegalStateException("HDMI is unavailable");
                ui.post(() -> { if (active && !busy) render(dump, supported, notice); });
            } catch (Exception e) {
                ui.post(() -> summary.setText("Unable to read HDMI settings. " + e.getMessage()));
            }
        });
    }

    private void render(String dump, String supported, String notice) {
        int focus = menu.indexOfChild(menu.getFocusedChild());
        menu.removeViews(3, menu.getChildCount()-3);
        modes.clear();
        Matcher m = Pattern.compile("\\[(\\d+)\\] DISP_TV_MOD_([A-Z0-9_]+)").matcher(supported);
        while (m.find()) {
            String name = m.group(2).replace("P_", "p · ").replace("I_", "i · ").replace("HZ", " Hz");
            modes.put(Integer.toString(Integer.parseInt(m.group(1))), name);
        }
        String mode = field(dump, "mode=(\\d+)");
        String format = field(dump, "format=(\\d+)");
        String space = field(dump, "dataspace: *(\\w+)");
        String pixel = field(dump, "pixelformat: *(\\w+)");
        Map<String,String> hdr = new LinkedHashMap<>();
        hdr.put("auto","Auto"); hdr.put("sdr","SDR"); hdr.put("hdr","HDR");
        Map<String,String> colors = new LinkedHashMap<>();
        colors.put("auto","Auto"); colors.put("rgb8","RGB · 8 bit"); colors.put("yuv444-8","YUV444 · 8 bit");
        String current = pixel.equals("AUTO") ? "auto" : pixel.equals("RGB888") ? "rgb8" : pixel.equals("YUV444") ? "yuv444-8" : "";
        String output = format.equals("0") ? "RGB" : format.equals("1") ? "YUV444" : pixel;
        summary.setText("Output    " + modes.getOrDefault(mode,mode) + "    /    " + output);
        row("TV HDR mode", "-c", space.toLowerCase(java.util.Locale.ROOT), hdr);
        row("Color format", "-f", current, colors);
        row("Resolution", "-s", mode, modes);
        hint = text(notice == null ? "Choose a setting with OK. Unconfirmed changes revert after 15 seconds." : notice, 14, MUTED);
        menu.getChildAt(focus >= 3 && focus <= 5 ? focus : 3).requestFocus();
    }

    private void row(String title, String flag, String old, Map<String,String> choices) {
        Button button = new Button(this);
        button.setAllCaps(false);
        button.setGravity(Gravity.CENTER_VERTICAL);
        button.setPadding(dp(20), 0, dp(20), 0);
        button.setTextSize(18);
        button.setText(title + "       " + choices.getOrDefault(old, "Unavailable"));
        button.setOnFocusChangeListener((v,f) -> paint(button,f));
        paint(button,false);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1,dp(56));
        lp.topMargin = dp(9);
        menu.addView(button,lp);
        button.setOnClickListener(v -> {
            if (busy) return;
            if (!choices.containsKey(old)) {
                hint.setText("Cannot safely restore this setting. No changes made.");
                return;
            }
            String[] values = choices.keySet().toArray(new String[0]);
            int selected = java.util.Arrays.asList(values).indexOf(old);
            new AlertDialog.Builder(this).setTitle(title)
                .setSingleChoiceItems(choices.values().toArray(new String[0]), selected, (dlg,i) -> {
                    dlg.dismiss();
                    if (!values[i].equals(old)) preview(flag,old,values[i]);
                }).show();
        });
    }

    private void paint(Button b, boolean focused) {
        GradientDrawable bg = new GradientDrawable();
        bg.setCornerRadius(dp(9));
        bg.setColor(focused ? BLUE : 0xff223249);
        b.setBackground(bg);
        b.setTextColor(focused ? Color.BLACK : WHITE);
    }

    private void change(String flag, String value, java.util.function.Consumer<Boolean> done) {
        io.execute(() -> {
            boolean ok;
            try {
                String result = run("-o","0",flag,value);
                ok = !result.toLowerCase(java.util.Locale.ROOT).contains("fail")
                    && (result.contains("success") || result.contains("Switch to mode"));
                if (ok && "-c".equals(flag) && "hdr".equals(value)) {
                    String after = field(run("-o","0","-d"), "dataspace: *(\\w+)");
                    if (!"HDR".equalsIgnoreCase(after)) {
                        ui.post(() -> {
                            revert = null;
                            finishChange("HDR is not supported by this display.");
                        });
                        return;
                    }
                }
            } catch (Exception e) { ok = false; }
            final boolean success = ok;
            ui.post(() -> done.accept(success));
        });
    }

    private void finishChange(String notice) {
        busy = false;
        if (isDestroyed()) io.shutdown();
        else if (active) refresh(notice);
    }

    private void preview(String flag, String old, String value) {
        busy = true;
        hint.setText("Applying display settings…");
        revert = () -> {
            if (revert == null) return;
            revert = null;
            if (confirm != null) confirm.dismiss();
            change(flag,old,ok -> finishChange(ok ? "Previous setting restored." : "Check the HDMI output. Restore could not be verified."));
        };
        final Runnable rollback = revert;
        change(flag,value,ok -> {
            if (rollback != revert) return;
            if (!ok || !active) { rollback.run(); return; }
            confirm = new AlertDialog.Builder(this).setTitle("Keep these display settings?")
                .setMessage("Reverting in 15 seconds")
                .setPositiveButton("Keep", (dlg,i) -> {
                    revert = null;
                    finishChange("Display setting saved.");
                })
                .setNegativeButton("Revert", (dlg,i) -> rollback.run())
                .setOnCancelListener(dlg -> rollback.run()).show();
            confirm.getButton(AlertDialog.BUTTON_NEGATIVE).requestFocus();
            long end = SystemClock.elapsedRealtime() + 15000;
            ui.postDelayed(new Runnable() {
                public void run() {
                    if (revert != rollback) return;
                    long remaining = end - SystemClock.elapsedRealtime();
                    if (remaining <= 0) { rollback.run(); return; }
                    confirm.setMessage("Reverting in " + ((remaining+999)/1000) + " seconds");
                    ui.postDelayed(this, 500);
                }
            },500);
        });
    }
}
