package pk.reshare;

import java.io.Serializable;
import java.util.LinkedHashMap;
import java.util.Map;

/** What the server remembers about a signed-in user. IDs always come from here, never from the request body. */
public record SessionUser(int userId, String name, String role, Integer orgId, String org, Integer rid, Integer vid)
        implements Serializable {

    /** The JSON the page expects after login: {name, role, org, rid, vid}. */
    public Map<String, Object> toJson() {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("name", name);
        m.put("role", role);
        m.put("org", org);
        m.put("rid", rid);
        m.put("vid", vid);
        return m;
    }
}
