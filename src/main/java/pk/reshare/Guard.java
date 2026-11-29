package pk.reshare;

import jakarta.servlet.http.HttpSession;
import org.springframework.stereotype.Component;

import java.util.Arrays;
import java.util.Map;

/** Sign-in and role checks used by every protected endpoint. */
@Component
public class Guard {
    private final Db db;

    public Guard(Db db) {
        this.db = db;
    }

    /** The signed-in user. Also re-checks Is_active so a suspended user is signed out on the next request. */
    public SessionUser user(HttpSession s) {
        if (!(s.getAttribute("user") instanceof SessionUser u)) throw new ApiException(401, "Please sign in");
        Map<String, Object> r = db.first("SELECT Is_active FROM Users WHERE User_ID = ?", u.userId());
        if (r == null || !Rows.truthy(r.get("Is_active"))) {
            s.invalidate();
            throw new ApiException(401, "This account is suspended. Please contact an administrator.");
        }
        return u;
    }

    public SessionUser need(HttpSession s, String... roles) {
        SessionUser u = user(s);
        if (!Arrays.asList(roles).contains(u.role())) throw new ApiException(403, "You are not allowed to do this");
        return u;
    }
}
