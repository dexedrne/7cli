package quest.dexedrne.sevenduo;

import android.app.*;
import android.content.Intent;
import android.graphics.Typeface;
import android.net.Uri;
import android.os.*;
import android.security.keystore.*;
import android.text.*;
import android.text.style.ForegroundColorSpan;
import android.util.Base64;
import android.view.*;
import android.view.inputmethod.EditorInfo;
import android.widget.*;
import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.security.KeyStore;
import java.util.*;
import java.util.concurrent.*;
import javax.crypto.*;
import javax.crypto.spec.GCMParameterSpec;
import javax.net.ssl.HttpsURLConnection;
import org.json.*;

public final class Terminal extends Activity {
    static final String HUB = "https://sevensevenseven.net";
    static final String CHAT = "https://www.remilia.net/api/v1/global-chat/messages";
    static final int BG = 0xff141620, BAR = 0xff1f2231, GREEN = 0xff64df83,
        WHITE = 0xffeff1f7, DIM = 0xff9da6bf, PINK = 0xffffa6b7, CYAN = 0xff65dbd6;
    final Handler main = new Handler(Looper.getMainLooper());
    final ExecutorService worker = Executors.newSingleThreadExecutor();
    final Runnable tick = this::update;
    LinearLayout root, lines;
    ScrollView history;
    TextView status, target;
    EditText input;
    String handle, token, access;
    long until, deadline;
    JSONObject login, reply;
    boolean preview, active, busy;
    List<JSONObject> messages = new ArrayList<>();
    String find = "";

    @Override public void onCreate(Bundle saved) {
        super.onCreate(saved);
        root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setBackgroundColor(BG);
        setContentView(root);
        if (Build.VERSION.SDK_INT >= 30) {
            getWindow().setDecorFitsSystemWindows(false);
            root.setOnApplyWindowInsetsListener((v, insets) -> {
                android.graphics.Insets area = insets.getInsets(WindowInsets.Type.systemBars()
                    | WindowInsets.Type.displayCutout() | WindowInsets.Type.ime());
                v.setPadding(area.left, area.top, area.right, area.bottom);
                return insets;
            });
        }
        home();
        try {
            String stored = getPreferences(0).getString("saved", null);
            if (stored != null) {
                byte[] bytes = Base64.decode(stored, Base64.NO_WRAP);
                Cipher c = Cipher.getInstance("AES/GCM/NoPadding");
                c.init(Cipher.DECRYPT_MODE, key(), new GCMParameterSpec(128, bytes, 0, 12));
                JSONObject account = new JSONObject(new String(c.doFinal(bytes, 12, bytes.length-12), StandardCharsets.UTF_8));
                token = account.getString("token");
                handle = account.getString("handle");
                chat();
            }
        } catch (Exception e) { status.setText("Couldn’t open saved session. Sign in again."); }
    }

    SecretKey key() throws Exception {
        KeyStore store = KeyStore.getInstance("AndroidKeyStore");
        store.load(null);
        if (store.containsAlias("cli")) return (SecretKey)store.getKey("cli", null);
        KeyGenerator gen = KeyGenerator.getInstance("AES", "AndroidKeyStore");
        gen.init(new KeyGenParameterSpec.Builder("cli", KeyProperties.PURPOSE_ENCRYPT | KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes("GCM").setEncryptionPaddings("NoPadding").build());
        return gen.generateKey();
    }

    void save(String next, String name) throws Exception {
        if (next.isEmpty() || name.isEmpty()) throw new IOException();
        Cipher c = Cipher.getInstance("AES/GCM/NoPadding");
        c.init(Cipher.ENCRYPT_MODE, key());
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        bytes.write(c.getIV());
        bytes.write(c.doFinal(new JSONObject().put("token", next).put("handle", name).toString().getBytes(StandardCharsets.UTF_8)));
        String encoded = Base64.encodeToString(bytes.toByteArray(), Base64.NO_WRAP);
        if (!getPreferences(0).edit().putString("saved", encoded).commit()) throw new IOException();
        token = next;
        handle = name;
    }

    @Override protected void onResume() { super.onResume(); active = true; schedule(0); }
    @Override protected void onPause() { active = false; main.removeCallbacks(tick); super.onPause(); }
    @Override protected void onDestroy() { worker.shutdownNow(); main.removeCallbacksAndMessages(null); super.onDestroy(); }

    void schedule(int delay) {
        main.removeCallbacks(tick);
        if (active && !preview && (token != null || login != null)) main.postDelayed(tick, delay);
    }

    int dp(int p) { return Math.round(p * getResources().getDisplayMetrics().density); }
    TextView label(String value, int color) {
        TextView v = new TextView(this);
        v.setTypeface(Typeface.MONOSPACE);
        v.setTextSize(15);
        v.setText(value);
        v.setTextColor(color);
        v.setPadding(dp(14), dp(9), dp(14), dp(9));
        return v;
    }

    TextView action(String value, Runnable onTap) {
        TextView v = label(value, GREEN);
        v.setBackgroundColor(BAR);
        v.setGravity(Gravity.CENTER);
        v.setMinHeight(dp(48));
        v.setOnClickListener(x -> onTap.run());
        return v;
    }

    void home() {
        root.removeAllViews();
        ScrollView scroll = new ScrollView(this);
        scroll.setFillViewport(true);
        LinearLayout content = new LinearLayout(this);
        content.setGravity(Gravity.CENTER_VERTICAL);
        content.setOrientation(LinearLayout.VERTICAL);
        int pad = dp(20);
        content.setPadding(pad, pad, pad, pad);
        scroll.addView(content);
        root.addView(scroll, new LinearLayout.LayoutParams(-1, -1));
        content.addView(label("~guest> 7cli", GREEN));
        TextView banner = label("7CLI ✿", WHITE);
        banner.setTypeface(Typeface.MONOSPACE, Typeface.BOLD);
        banner.setTextSize(48);
        content.addView(banner);
        content.addView(label("[global]  remilia.net\n[auth]    777.network\n[tag]     off", CYAN));
        status = label("", PINK);
        content.addView(status);
        TextView start = action("Sign in with 777  ↗", this::start);
        start.setBackgroundColor(GREEN);
        start.setTextColor(BG);
        content.addView(start);
        content.addView(action("[ Try offline preview ]", () -> {
            if (busy) return;
            login = null;
            preview = true;
            handle = "guest";
            String[] users = {"ribbon", "canal", "iris", "canal", "guest", "ribbon"};
            String[] sample = {"gm everybody","anyone playing saloon?","i have 3 chips left","plenty","on the train rn","deal me in"};
            for (int i=0; i<users.length; i++) {
                try { messages.add(new JSONObject().put("id", i+1).put("text", sample[i])
                    .put("author",new JSONObject().put("handle", users[i]))); }
                catch (JSONException impossible) { throw new AssertionError(impossible); }
            }
            chat();
        }));
        content.addView(label("\nOriginal 7CLI by Sneed (~777)\nUnofficial mobile port · MIT", DIM));
    }

    void chat() {
        root.removeAllViews();
        TextView top = action("7CLI /global  " + (preview ? "[preview]" : "[mobile]") + "   /help", this::help);
        top.setTextColor(WHITE);
        root.addView(top);
        history = new ScrollView(this);
        lines = new LinearLayout(this);
        lines.setOrientation(LinearLayout.VERTICAL);
        history.addView(lines);
        root.addView(history, new LinearLayout.LayoutParams(-1, 0, 1));
        status = label("", PINK);
        root.addView(status);
        target = action("", () -> { reply = null; target.setVisibility(View.GONE); });
        target.setVisibility(View.GONE);
        root.addView(target);
        LinearLayout row = new LinearLayout(this);
        row.setBackgroundColor(BAR);
        row.addView(action("~" + handle + ">", this::help));
        input = new EditText(this);
        input.setSingleLine(true);
        input.setImeOptions(EditorInfo.IME_ACTION_SEND | EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING);
        input.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS);
        input.setTypeface(Typeface.MONOSPACE);
        input.setTextColor(WHITE);
        input.setTextSize(15);
        input.setHint("chat or /help");
        input.setHintTextColor(DIM);
        input.setOnEditorActionListener((v, id, e) -> {
            if (e == null || e.getAction() == KeyEvent.ACTION_DOWN) submit();
            return true;
        });
        row.addView(input, new LinearLayout.LayoutParams(0, -2, 1));
        TextView send = action("↵", this::submit);
        send.setContentDescription("Send");
        send.setTextColor(BG);
        send.setBackgroundColor(GREEN);
        row.addView(send);
        root.addView(row);
        render();
    }

    String author(JSONObject m) {
        JSONObject a = m.optJSONObject("author");
        return a == null ? "unknown" : a.optString("handle", a.optString("username", "unknown"));
    }

    void render() {
        boolean bottom = !history.canScrollVertically(1);
        lines.removeAllViews();
        for (JSONObject m: messages) {
            String name = author(m);
            String prefix = "~" + name + ": ";
            String body = m.optString("text", "");
            if (body.isEmpty()) body = "[attachment]";
            if (!(prefix+body).toLowerCase(Locale.ROOT).contains(find)) continue;
            SpannableString line = new SpannableString(prefix + body);
            int tint = name.equals(handle) ? GREEN : new int[]{PINK,CYAN,0xffffc960,0xffd999ff}[name.hashCode() & 3];
            line.setSpan(new ForegroundColorSpan(tint), 0, prefix.length(), 0);
            TextView v = label("", WHITE);
            v.setText(line);
            v.setOnClickListener(x -> {
                reply = m;
                target.setText("↩ ~" + name + "   ×");
                target.setVisibility(View.VISIBLE);
            });
            lines.addView(v);
        }
        if (bottom) history.post(() -> history.fullScroll(View.FOCUS_DOWN));
        status.setText(find.isEmpty() ? "" : "/find " + find + " · /find to clear");
    }

    void help() {
        new AlertDialog.Builder(this).setTitle("7CLI · Sneed (~777)")
            .setMessage("Tap a line to reply.\n/find words · filter chat\n/find · clear filter\n/who · recent speakers\n/logout · leave this session")
            .setPositiveButton("Close", null).setNegativeButton(preview ? "Exit preview" : "Sign out", (d,i) -> leave()).show();
    }

    void leave() {
        if (busy) { status.setText("Wait for the current request to finish."); return; }
        if (!preview && !getPreferences(0).edit().clear().commit()) { status.setText("Couldn’t remove saved session."); return; }
        String old = token;
        preview = false;
        login = reply = null;
        token = handle = access = null;
        find = "";
        messages.clear();
        home();
        schedule(0);
        if (old != null) worker.execute(() -> {
            try { call(HUB+"/cli/logout", new JSONObject(), old); }
            catch (Exception e) { main.post(() -> { if (token == null) status.setText("Signed out locally. Revocation unconfirmed."); }); }
        });
    }

    void submit() {
        String original = input.getText().toString();
        String text = original.trim();
        if (text.isEmpty()) return;
        if (busy) { status.setText("Still connecting. Try again in a moment."); return; }
        if (text.startsWith("/")) {
            if (text.equals("/logout")) {
                new AlertDialog.Builder(this).setMessage(preview ? "Exit preview?" : "Sign out on this phone?")
                    .setPositiveButton("Yes", (d,i) -> leave()).setNegativeButton("Cancel", null).show();
                return;
            }
            if (text.equals("/help")) help();
            else if (text.equals("/find") || text.startsWith("/find ")) {
                find = text.substring(5).trim().toLowerCase(Locale.ROOT);
                render();
            } else if (text.equals("/who")) {
                TreeSet<String> speakers = new TreeSet<>();
                for (JSONObject m: messages) speakers.add("~"+author(m));
                new AlertDialog.Builder(this).setTitle("Recent speakers").setMessage(String.join("\n", speakers))
                    .setPositiveButton("Close",null).show();
            } else { status.setText("Unknown command. Try /help."); return; }
            input.setText("");
            return;
        }
        if (preview) { status.setText("Preview only. No message sent."); return; }
        JSONObject selected = reply;
        run(() -> {
            JSONObject payload = new JSONObject().put("text",text);
            if (selected != null) payload.put("reply_to_id", selected.getString("id"));
            request(payload);
            return () -> {
                if (original.equals(input.getText().toString())) input.setText("");
                if (reply == selected) { reply = null; target.setVisibility(View.GONE); }
                find = "";
                schedule(0);
            };
        });
    }

    void start() {
        if (busy) return;
        login = null;
        status.setText("Starting sign-in…");
        run(() -> {
            JSONObject ticket = call(HUB+"/cli/start", new JSONObject(), null);
            String code = ticket.getString("code");
            if (ticket.getString("secret").isEmpty() || code.isEmpty()) throw new IOException();
            return () -> {
                login = ticket;
                deadline = System.currentTimeMillis() + Math.min(600,ticket.optInt("expiresIn",300))*1000L;
                status.setText("Approve " + code + " and return here.");
                try { startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(HUB + "/cli/auth?code=" + Uri.encode(code)))); }
                catch (Exception e) { status.setText("Open 777 in a browser to approve " + code); }
            };
        });
    }

    void update() {
        if (!active || preview || busy) return;
        if (login != null) {
            if (System.currentTimeMillis() >= deadline) { login = null; status.setText("Code expired. Sign in again."); return; }
            JSONObject ticket = login;
            run(() -> {
                JSONObject result = call(HUB + "/cli/poll", new JSONObject().put("code",ticket.getString("code"))
                    .put("secret",ticket.getString("secret")), null);
                if ("expired".equals(result.optString("status"))) throw new Expired();
                if (!"ok".equals(result.optString("status"))) return () -> {};
                save(result.getString("cliToken"), result.getString("handle"));
                return () -> { login = null; chat(); schedule(0); };
            });
        } else if (token != null) {
            run(() -> {
                JSONObject result = request(null);
                JSONObject page = result.optJSONObject("data");
                JSONArray arr = (page == null ? result : page).getJSONArray("messages");
                ArrayList<JSONObject> sorted = new ArrayList<>();
                for (int i=0; i<arr.length(); i++) {
                    JSONObject m = arr.getJSONObject(i);
                    if (m.has("id")) sorted.add(m);
                }
                sorted.sort(Comparator.comparingInt((JSONObject m) -> m.optString("id").length())
                    .thenComparing(m -> m.optString("id")));
                return () -> { messages = sorted; render(); };
            });
        }
    }

    interface Job { Runnable work() throws Exception; }
    void run(Job job) {
        busy = true;
        main.removeCallbacks(tick);
        worker.execute(() -> {
            try {
                Runnable done = job.work();
                main.post(() -> {
                    if (isDestroyed()) return;
                    busy = false;
                    schedule(login != null ? 2000 : 4000);
                    done.run();
                });
            } catch (Exception e) {
                main.post(() -> {
                    if (isDestroyed()) return;
                    busy = false;
                    if (e instanceof Expired) { leave(); status.setText("Session expired. Sign in again."); }
                    else { status.setText("Request failed. Check connection or sign in again."); schedule(30000); }
                });
            }
        });
    }

    static class Expired extends IOException {}
    JSONObject request(JSONObject body) throws Exception {
        for (int attempt = 0; attempt < 2; attempt++) {
            if (access == null || until < System.currentTimeMillis()+60000) {
                JSONObject grant = call(HUB+"/cli/token",new JSONObject().put("silent",true),token);
                String fresh = grant.optString("cliToken", token);
                if (!fresh.equals(token)) save(fresh, handle);
                access = grant.getString("token");
                until = grant.optLong("until",System.currentTimeMillis()+240000);
            }
            try { return call(CHAT+(body == null ? "?limit=50" : ""), body, access); }
            catch (Expired e) { access = null; }
        }
        throw new Expired();
    }

    JSONObject call(String address, JSONObject body, String auth) throws Exception {
        HttpsURLConnection c = (HttpsURLConnection)new URL(address).openConnection();
        try {
            c.setInstanceFollowRedirects(false);
            c.setConnectTimeout(12000);
            c.setReadTimeout(12000);
            c.setUseCaches(false);
            c.setRequestProperty("User-Agent","7cli/0.3.3 (Android)");
            c.setRequestProperty("Accept","application/json");
            if (auth != null) c.setRequestProperty("Authorization","Bearer "+auth);
            if (body != null) {
                c.setDoOutput(true);
                c.setRequestProperty("Content-Type","application/json");
                byte[] data = body.toString().getBytes(StandardCharsets.UTF_8);
                c.setFixedLengthStreamingMode(data.length);
                try (OutputStream out = c.getOutputStream()) { out.write(data); }
            }
            int code = c.getResponseCode();
            if (code == 401 || (code == 404 && address.endsWith("/cli/poll"))) throw new Expired();
            if (code < 200 || code >= 300) throw new IOException();
            try (InputStream in = c.getInputStream(); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
                byte[] buf = new byte[8192];
                int n;
                while ((n = in.read(buf)) != -1) {
                    if (out.size()+n > 4*1024*1024) throw new IOException();
                    out.write(buf,0,n);
                }
                return out.size() == 0 ? new JSONObject() : new JSONObject(out.toString("UTF-8"));
            }
        } finally { c.disconnect(); }
    }
}
