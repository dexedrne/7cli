package quest.dexedrne.sevenduo;

import java.net.URI;
import java.util.*;
import org.json.*;

final class Chat {
    static String text(JSONObject object, String key, String fallback) {
        return object == null || object.isNull(key) ? fallback : object.optString(key, fallback);
    }

    static String required(JSONObject object, String key) throws JSONException {
        Object value = object.get(key);
        if (!(value instanceof String) || ((String)value).trim().isEmpty()) throw new JSONException("Missing " + key);
        return (String)value;
    }

    static String author(JSONObject message) {
        JSONObject a = message.optJSONObject("author");
        return text(a, "handle", text(a, "username", "unknown"));
    }

    static List<JSONObject> page(JSONObject result) throws JSONException {
        JSONObject data = result.optJSONObject("data");
        JSONArray items = (data == null ? result : data).getJSONArray("messages");
        Map<String,JSONObject> sorted = new TreeMap<>(Comparator.comparingInt(String::length).thenComparing(String::compareTo));
        for (int i=0; i<items.length(); i++) {
            JSONObject m = items.optJSONObject(i);
            String id = text(m, "id", "");
            if (!id.isEmpty()) sorted.put(id, m);
        }
        return new ArrayList<>(sorted.values());
    }

    static JSONObject latest(List<JSONObject> messages, String name, String me) {
        for (int i=messages.size()-1; i>=0; i--) {
            JSONObject m = messages.get(i);
            if (name == null ? !author(m).equalsIgnoreCase(me) : author(m).equalsIgnoreCase(name)) return m;
        }
        return null;
    }

    static URI media(JSONObject item) {
        String raw = text(item, "url", text(item, "thumbnail_url", "")).trim();
        if (raw.isEmpty()) return null;
        try {
            URI link = URI.create("https://www.remilia.net/").resolve(raw);
            if ("https".equals(link.getScheme()) && link.getHost() != null && link.getUserInfo() == null) return link;
        } catch (IllegalArgumentException ignored) {}
        return null;
    }
}
