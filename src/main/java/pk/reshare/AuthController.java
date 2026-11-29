package pk.reshare;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpSession;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.ResponseEntity;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;

import static pk.reshare.Util.*;

@RestController
@RequestMapping("/api")
public class AuthController {
    private final Db db;
    private final Guard guard;
    private final TransactionTemplate tx;
    private final BCryptPasswordEncoder encoder = new BCryptPasswordEncoder();

    public AuthController(Db db, Guard guard, TransactionTemplate tx) {
        this.db = db;
        this.guard = guard;
        this.tx = tx;
    }

    private void startSession(HttpServletRequest req, SessionUser u) {
        HttpSession s = req.getSession(true);
        req.changeSessionId();            // new session ID after login (prevents session fixation)
        s.setAttribute("user", u);
    }

    @PostMapping("/login")
    public Map<String, Object> login(@RequestBody Map<String, Object> b, HttpServletRequest req) {
        String email = clean(b.get("email")).toLowerCase();
        String password = clean(b.get("password"));
        Map<String, Object> r = db.first("""
                SELECT u.User_ID, u.Full_Name, u.Password_hash, u.Is_active, r.Role_Name,
                       o.Organization_ID, o.Organization_Name, rp.Recipient_ID, v.Volunteer_ID
                FROM Users u
                JOIN Roles r ON r.Role_ID = u.Role_ID
                LEFT JOIN Organizations o ON o.Organization_ID = u.Organization_ID
                LEFT JOIN Recipient_Profiles rp ON rp.Organization_ID = u.Organization_ID
                LEFT JOIN Volunteers v ON v.User_ID = u.User_ID
                WHERE u.Email = ?""", email);
        if (r == null || password.length() > 72 || !encoder.matches(password, (String) r.get("Password_hash")))
            throw new ApiException(400, "Wrong email or password");
        if (!Rows.truthy(r.get("Is_active")))
            throw new ApiException(400, "This account is suspended. Please contact an administrator.");
        SessionUser u = new SessionUser(integer(r.get("User_ID"), "User"), (String) r.get("Full_Name"),
                (String) r.get("Role_Name"), intOrNull(r.get("Organization_ID")), (String) r.get("Organization_Name"),
                intOrNull(r.get("Recipient_ID")), intOrNull(r.get("Volunteer_ID")));
        startSession(req, u);
        return u.toJson();
    }

    @PostMapping("/signup")
    public Map<String, Object> signup(@RequestBody Map<String, Object> b, HttpServletRequest req) {
        String role = clean(b.get("role"));
        if (!List.of("Donor", "Recipient", "Volunteer").contains(role))
            throw new ApiException(400, "Coordinator accounts are created by an administrator");
        String name = required("Name", b.get("name"), 80);
        String email = clean(b.get("email")).toLowerCase();
        max("Email", email, 100);
        if (!email.matches("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$")) throw new ApiException(400, "Enter a valid email address");
        String password = clean(b.get("password"));
        if (password.length() < 6) throw new ApiException(400, "Password must be at least 6 characters");
        if (password.length() > 72) throw new ApiException(400, "Password is too long (maximum 72 characters)");
        boolean needsOrg = !role.equals("Volunteer");
        String org = clean(b.get("org"));
        if (needsOrg && org.isEmpty()) throw new ApiException(400, "Organization is required for this role");
        max("Organization", org, 100);
        String phone = clean(b.get("phone")), address = clean(b.get("address")), city = clean(b.get("city"));
        max("Phone", phone, 18);
        max("Address", address, 250);
        max("City", city, 80);

        SessionUser u;
        try {
            // Plain inserts only, so a TransactionTemplate is fine here (the stored procedures are not used).
            u = tx.execute(status -> {
                if (db.first("SELECT 1 FROM Users WHERE Email = ?", email) != null)
                    throw new ApiException(400, "An account with this email already exists");
                int roleId = integer(db.first("SELECT Role_ID FROM Roles WHERE Role_Name = ?", role).get("Role_ID"), "Role");
                Integer orgId = null, rid = null, vid = null;
                if (needsOrg) {
                    Map<String, Object> existing = db.first(
                            "SELECT Organization_ID, Organization_type FROM Organizations WHERE LOWER(Organization_Name) = LOWER(?)", org);
                    if (existing != null) {
                        // Same organization name: join it instead of creating a duplicate.
                        orgId = integer(existing.get("Organization_ID"), "Organization");
                        String type = (String) existing.get("Organization_type");
                        if (!type.equals(role) && !type.equals("Both"))
                            db.update("UPDATE Organizations SET Organization_type = 'Both' WHERE Organization_ID = ?", orgId);
                    } else {
                        orgId = db.insert("""
                                INSERT INTO Organizations (Organization_Name, Organization_type, Address, City, Contact_phone, Contact_email)
                                VALUES (?,?,?,?,?,?)""", org, role, nul(address), nul(city), nul(phone), email);
                    }
                }
                int userId = db.insert("""
                        INSERT INTO Users (Role_ID, Organization_ID, Full_Name, Email, Password_hash, Phone)
                        VALUES (?,?,?,?,?,?)""", roleId, orgId, name, email, encoder.encode(password), nul(phone));
                if (role.equals("Recipient")) {
                    Map<String, Object> p = db.first("SELECT Recipient_ID FROM Recipient_Profiles WHERE Organization_ID = ?", orgId);
                    rid = p != null ? integer(p.get("Recipient_ID"), "Recipient")
                            : db.insert("INSERT INTO Recipient_Profiles (Organization_ID) VALUES (?)", orgId);   // new ones start as Pending
                }
                if (role.equals("Volunteer"))
                    vid = db.insert("INSERT INTO Volunteers (User_ID) VALUES (?)", userId);
                return new SessionUser(userId, name, role, orgId, needsOrg ? org : null, rid, vid);
            });
        } catch (DuplicateKeyException e) {
            throw new ApiException(400, "An account with this email already exists");
        }
        startSession(req, u);
        return u.toJson();
    }

    @PostMapping("/logout")
    public ResponseEntity<Void> logout(HttpServletRequest req) {
        HttpSession s = req.getSession(false);
        if (s != null) s.invalidate();
        return ResponseEntity.noContent().build();
    }

    /** Lets the page restore the signed-in user after a refresh. */
    @GetMapping("/me")
    public Map<String, Object> me(HttpSession s) {
        return guard.user(s).toJson();
    }

    /** Public numbers for the home page. */
    @GetMapping("/stats")
    public Map<String, Object> stats() {
        return db.first("""
                SELECT COUNT(*) AS listings, COALESCE(SUM(Remaining_Quantity), 0) AS units
                FROM v_Donation_Details
                WHERE Status IN ('Available','Partially_Reserved') AND Expiry_at > NOW() AND Remaining_Quantity > 0""");
    }
}
