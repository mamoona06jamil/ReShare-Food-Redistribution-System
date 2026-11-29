package pk.reshare;

import jakarta.servlet.http.HttpSession;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.ResponseEntity;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.web.bind.annotation.*;

import java.math.BigDecimal;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Map;

import static pk.reshare.Util.*;

/** Volunteers and pickups, recipient verification, reports and user administration. */
@RestController
@RequestMapping("/api")
public class OpsController {
    private final Db db;
    private final Guard guard;
    private final BCryptPasswordEncoder encoder = new BCryptPasswordEncoder();

    public OpsController(Db db, Guard guard) {
        this.db = db;
        this.guard = guard;
    }

    // --------------------------------------------------------------- volunteers

    /** Volunteers who can take a pickup right now (used by the Assign dialog). */
    @GetMapping("/volunteers")
    public List<Map<String, Object>> availableVolunteers(HttpSession s) {
        guard.need(s, "Coordinator");
        return db.rows("""
                SELECT v.Volunteer_ID, u.Full_Name
                FROM Volunteers v JOIN Users u ON u.User_ID = v.User_ID
                WHERE v.Availability_Status = 'Available' AND u.Is_active = TRUE
                ORDER BY u.Full_Name""");
    }

    @GetMapping("/volunteers/overview")
    public List<Map<String, Object>> volunteerOverview(HttpSession s) {
        guard.need(s, "Coordinator", "Administrator");
        return db.rows("""
                SELECT v.Volunteer_ID, u.Full_Name, v.Availability_Status,
                       COUNT(CASE WHEN pa.Status IN ('Assigned','Picked_Up') THEN 1 END) AS Active_Pickups,
                       COUNT(CASE WHEN pa.Status = 'Completed' THEN 1 END) AS Completed_Pickups
                FROM Volunteers v
                JOIN Users u ON u.User_ID = v.User_ID
                LEFT JOIN Pickup_Assignments pa ON pa.Volunteer_ID = v.Volunteer_ID
                GROUP BY v.Volunteer_ID, u.Full_Name, v.Availability_Status
                ORDER BY u.Full_Name""");
    }

    // ------------------------------------------------------------------ pickups

    @PostMapping("/assignments")
    public ResponseEntity<Void> assign(@RequestBody Map<String, Object> b, HttpSession s) {
        guard.need(s, "Coordinator");
        int reservationId = integer(b.get("reservationId"), "Reservation");
        int volunteerId = integer(b.get("volunteerId"), "Volunteer");
        LocalDateTime when = Rows.parse(b.get("scheduledAt"), "Pickup time");
        if (when.isBefore(Rows.now().minusMinutes(5))) throw new ApiException(400, "Pickup time is in the past");
        LocalDateTime expiry = db.time("""
                SELECT d.Expiry_at FROM Reservations r JOIN Donations d ON d.Donation_ID = r.Donation_ID
                WHERE r.Reservation_ID = ?""", reservationId);
        if (expiry == null) throw new ApiException(400, "Reservation not found");
        if (!when.isBefore(expiry)) throw new ApiException(400, "Pickup is scheduled after the food expires");
        db.call("{CALL sp_Assign_Volunteer(?,?,?)}", reservationId, volunteerId, when);
        return ResponseEntity.noContent().build();
    }

    /** Only the volunteer who owns the assignment may act on it. The procedures do not check this. */
    private void requireOwnAssignment(SessionUser u, int assignmentId) {
        Map<String, Object> a = db.first("SELECT Volunteer_ID FROM Pickup_Assignments WHERE Assignment_ID = ?", assignmentId);
        if (a == null) throw new ApiException(400, "Assignment not found");
        if (u.vid() == null || !u.vid().equals(intOrNull(a.get("Volunteer_ID"))))
            throw new ApiException(403, "This pickup is assigned to another volunteer");
    }

    @PutMapping("/assignments/{id}/pickup")
    public ResponseEntity<Void> pickup(@PathVariable("id") int id, HttpSession s) {
        SessionUser u = guard.need(s, "Volunteer");
        requireOwnAssignment(u, id);
        db.call("{CALL sp_Mark_Picked_Up(?)}", id);
        return ResponseEntity.noContent().build();
    }

    @PostMapping("/deliveries")
    public ResponseEntity<Void> deliver(@RequestBody Map<String, Object> b, HttpSession s) {
        SessionUser u = guard.need(s, "Volunteer");
        int assignmentId = integer(b.get("assignmentId"), "Assignment");
        String outcome = clean(b.get("outcome"));
        if (!List.of("Delivered", "Partial", "Failed").contains(outcome)) throw new ApiException(400, "Choose an outcome");
        BigDecimal qty = decimal(b.get("quantity"), "Quantity", true);
        String notes = clean(b.get("notes"));
        max("Notes", notes, 300);
        requireOwnAssignment(u, assignmentId);
        db.call("{CALL sp_Record_Delivery(?,?,?,?)}", assignmentId, qty, outcome, nul(notes));
        return ResponseEntity.noContent().build();
    }

    // -------------------------------------------------------------- recipients

    @GetMapping("/recipients")
    public List<Map<String, Object>> recipients(HttpSession s) {
        guard.need(s, "Coordinator", "Administrator");
        return db.rows("""
                SELECT rp.Recipient_ID, o.Organization_Name AS Organization, COALESCE(o.City, '') AS City,
                       COALESCE(o.Contact_phone, '') AS Contact_phone, rp.Verification_Status AS Status,
                       COALESCE(rp.Notes, '') AS Notes
                FROM Recipient_Profiles rp JOIN Organizations o ON o.Organization_ID = rp.Organization_ID
                ORDER BY FIELD(rp.Verification_Status, 'Pending', 'Verified', 'Rejected'), o.Organization_Name""");
    }

    @PutMapping("/recipients/{id}/verification")
    public ResponseEntity<Void> verify(@PathVariable("id") int id, @RequestBody Map<String, Object> b, HttpSession s) {
        guard.need(s, "Coordinator", "Administrator");
        String status = clean(b.get("status"));
        if (!List.of("Pending", "Verified", "Rejected").contains(status)) throw new ApiException(400, "Invalid status");
        if (db.update("UPDATE Recipient_Profiles SET Verification_Status = ? WHERE Recipient_ID = ?", status, id) == 0)
            throw new ApiException(400, "Recipient not found");
        return ResponseEntity.noContent().build();
    }

    // ----------------------------------------------------------------- reports

    @GetMapping("/reports/{name}")
    public List<Map<String, Object>> report(@PathVariable("name") String name, HttpSession s) {
        guard.need(s, "Coordinator", "Administrator");
        return switch (name) {
            case "by-category" -> db.rows("""
                    SELECT c.Category_Name, COUNT(*) AS Donations, SUM(d.Quantity) AS Total_Quantity
                    FROM Donations d JOIN Food_Categories c ON c.Category_ID = d.Category_ID
                    GROUP BY c.Category_ID, c.Category_Name ORDER BY Total_Quantity DESC""");
            case "by-status" -> db.rows("SELECT Status, COUNT(*) AS Total FROM Donations GROUP BY Status");
            case "volunteers" -> db.rows("""
                    SELECT u.Full_Name AS Volunteer, COUNT(pa.Assignment_ID) AS Completed_Pickups
                    FROM Volunteers v
                    JOIN Users u ON u.User_ID = v.User_ID
                    LEFT JOIN Pickup_Assignments pa ON pa.Volunteer_ID = v.Volunteer_ID AND pa.Status = 'Completed'
                    GROUP BY v.Volunteer_ID, u.Full_Name ORDER BY Completed_Pickups DESC""");
            case "delivered-per-recipient" -> db.rows("""
                    SELECT o.Organization_Name AS Recipient, SUM(dl.Delivered_Quantity) AS Total_Delivered
                    FROM Deliveries dl
                    JOIN Pickup_Assignments pa ON pa.Assignment_ID = dl.Assignment_ID
                    JOIN Reservations r ON r.Reservation_ID = pa.Reservation_ID
                    JOIN Recipient_Profiles rp ON rp.Recipient_ID = r.Recipient_ID
                    JOIN Organizations o ON o.Organization_ID = rp.Organization_ID
                    WHERE dl.Outcome IN ('Delivered', 'Partial')
                    GROUP BY o.Organization_ID, o.Organization_Name ORDER BY Total_Delivered DESC""");
            default -> throw new ApiException(404, "Unknown report");
        };
    }

    // ------------------------------------------------------------------- users

    @GetMapping("/users")
    public List<Map<String, Object>> users(HttpSession s) {
        guard.need(s, "Administrator");
        return db.rows("""
                SELECT u.User_ID AS id, u.Full_Name AS Name, u.Email AS Email, r.Role_Name AS Role,
                       COALESCE(o.Organization_Name, '') AS Organization,
                       IF(u.Is_active, 'Active', 'Suspended') AS Status
                FROM Users u
                JOIN Roles r ON r.Role_ID = u.Role_ID
                LEFT JOIN Organizations o ON o.Organization_ID = u.Organization_ID
                ORDER BY u.User_ID""");
    }

    @PostMapping("/users")
    public Map<String, Object> addCoordinator(@RequestBody Map<String, Object> b, HttpSession s) {
        guard.need(s, "Administrator");
        String name = required("Name", b.get("name"), 80);
        String email = clean(b.get("email")).toLowerCase();
        max("Email", email, 100);
        if (!email.matches("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$")) throw new ApiException(400, "Enter a valid email address");
        String password = clean(b.get("password"));
        if (password.length() < 6) throw new ApiException(400, "Password must be at least 6 characters");
        if (password.length() > 72) throw new ApiException(400, "Password is too long (maximum 72 characters)");
        int roleId = integer(db.first("SELECT Role_ID FROM Roles WHERE Role_Name = 'Coordinator'").get("Role_ID"), "Role");
        try {
            int id = db.insert("INSERT INTO Users (Role_ID, Full_Name, Email, Password_hash) VALUES (?,?,?,?)",
                    roleId, name, email, encoder.encode(password));
            return Map.of("id", id);
        } catch (DuplicateKeyException e) {
            throw new ApiException(400, "An account with this email already exists");
        }
    }

    @PutMapping("/users/{id}/status")
    public ResponseEntity<Void> setStatus(@PathVariable("id") int id, @RequestBody Map<String, Object> b, HttpSession s) {
        guard.need(s, "Administrator");
        String status = clean(b.get("status"));
        if (!List.of("Active", "Suspended").contains(status)) throw new ApiException(400, "Invalid status");
        Map<String, Object> t = db.first(
                "SELECT r.Role_Name FROM Users u JOIN Roles r ON r.Role_ID = u.Role_ID WHERE u.User_ID = ?", id);
        if (t == null) throw new ApiException(400, "User not found");
        if ("Administrator".equals(t.get("Role_Name"))) throw new ApiException(400, "Administrator accounts cannot be suspended");
        db.call("{CALL sp_Set_User_Active(?,?)}", id, status.equals("Active"));
        return ResponseEntity.noContent().build();
    }
}
