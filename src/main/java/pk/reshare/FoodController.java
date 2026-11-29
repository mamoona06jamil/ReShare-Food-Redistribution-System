package pk.reshare;

import jakarta.servlet.http.HttpSession;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.math.BigDecimal;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Map;

import static pk.reshare.Util.*;

/** Donations, categories and reservations. */
@RestController
@RequestMapping("/api")
public class FoodController {
    private final Db db;
    private final Guard guard;

    public FoodController(Db db, Guard guard) {
        this.db = db;
        this.guard = guard;
    }

    // ---------------------------------------------------------------- donations

    @GetMapping("/donations")
    public List<Map<String, Object>> donations(HttpSession s) {
        SessionUser u = guard.need(s, "Donor", "Recipient", "Coordinator", "Administrator");
        String base = "SELECT * FROM v_Donation_Details ";
        if (u.role().equals("Donor"))
            return db.rows(base + "WHERE Donor_ID = ? ORDER BY Listed_at DESC LIMIT 500", u.orgId());
        return db.rows(base + "ORDER BY Listed_at DESC LIMIT 500");
    }

    @PostMapping("/donations")
    public Map<String, Object> addDonation(@RequestBody Map<String, Object> b, HttpSession s) {
        SessionUser u = guard.need(s, "Donor");
        if (u.orgId() == null) throw new ApiException(400, "Your account has no organization");
        int categoryId = integer(b.get("categoryId"), "Category");
        String title = required("Title", b.get("title"), 150);
        String unit = required("Unit", b.get("unit"), 30);
        BigDecimal qty = decimal(b.get("quantity"), "Quantity", false);
        LocalDateTime expiry = Rows.parse(b.get("expiryAt"), "Expiry");
        if (!expiry.isAfter(Rows.now())) throw new ApiException(400, "Expiry must be in the future");
        String description = clean(b.get("descriptions"));
        int id = db.insert("""
                INSERT INTO Donations (Organization_ID, Category_ID, Title, Descriptions, Quantity, Unit, Expiry_at)
                VALUES (?,?,?,?,?,?,?)""", u.orgId(), categoryId, title, nul(description), qty, unit, expiry);
        return Map.of("id", id);
    }

    /** Not used by the page yet. Donor changes a quantity (never below what is reserved). */
    @PutMapping("/donations/{id}/quantity")
    public ResponseEntity<Void> updateQuantity(@PathVariable("id") int id, @RequestBody Map<String, Object> b, HttpSession s) {
        SessionUser u = guard.need(s, "Donor");
        Map<String, Object> d = db.first("SELECT Organization_ID FROM Donations WHERE Donation_ID = ?", id);
        if (d == null) throw new ApiException(400, "Donation not found");
        if (!u.orgId().equals(intOrNull(d.get("Organization_ID"))))
            throw new ApiException(403, "You can only edit your own donations");
        db.call("{CALL sp_Update_Donation_Quantity(?,?)}", id, decimal(b.get("quantity"), "Quantity", false));
        return ResponseEntity.noContent().build();
    }

    // --------------------------------------------------------------- categories

    @GetMapping("/categories")
    public List<Map<String, Object>> categories(HttpSession s) {
        guard.user(s);
        return db.rows("SELECT Category_ID, Category_Name FROM Food_Categories ORDER BY Category_Name");
    }

    @PostMapping("/categories")
    public Map<String, Object> addCategory(@RequestBody Map<String, Object> b, HttpSession s) {
        guard.need(s, "Administrator");
        String name = required("Category name", b.get("name"), 50);
        try {
            return Map.of("id", db.insert("INSERT INTO Food_Categories (Category_Name) VALUES (?)", name));
        } catch (DuplicateKeyException e) {
            throw new ApiException(400, "That category already exists");
        }
    }

    @PutMapping("/categories/{id}")
    public ResponseEntity<Void> renameCategory(@PathVariable("id") int id, @RequestBody Map<String, Object> b, HttpSession s) {
        guard.need(s, "Administrator");
        String name = required("Category name", b.get("name"), 50);
        try {
            db.update("UPDATE Food_Categories SET Category_Name = ? WHERE Category_ID = ?", name, id);
        } catch (DuplicateKeyException e) {
            throw new ApiException(400, "That category already exists");
        }
        return ResponseEntity.noContent().build();
    }

    @DeleteMapping("/categories/{id}")
    public ResponseEntity<Void> deleteCategory(@PathVariable("id") int id, HttpSession s) {
        guard.need(s, "Administrator");
        if (db.first("SELECT 1 FROM Donations WHERE Category_ID = ? LIMIT 1", id) != null)
            throw new ApiException(400, "This category is in use and cannot be deleted");
        db.update("DELETE FROM Food_Categories WHERE Category_ID = ?", id);
        return ResponseEntity.noContent().build();
    }

    // ------------------------------------------------------------- reservations

    @PostMapping("/reservations")
    public Map<String, Object> reserve(@RequestBody Map<String, Object> b, HttpSession s) {
        SessionUser u = guard.need(s, "Recipient");
        if (u.rid() == null) throw new ApiException(400, "Your account is not linked to a recipient organization");
        int donationId = integer(b.get("donationId"), "Donation");
        BigDecimal qty = decimal(b.get("quantity"), "Quantity", false);
        // The recipient comes from the session, never from the request body.
        int id = db.callOut("{CALL sp_Reserve_Donation(?,?,?,?)}", donationId, u.rid(), qty);
        return Map.of("id", id);
    }

    @GetMapping("/reservations")
    public List<Map<String, Object>> reservations(HttpSession s) {
        SessionUser u = guard.user(s);
        String base = "SELECT * FROM v_Reservation_Details ";
        String order = " ORDER BY Reserved_at DESC LIMIT 500";
        return switch (u.role()) {
            case "Recipient" -> db.rows(base + "WHERE Recipient_ID = ?" + order, u.rid());
            case "Donor" -> db.rows(base + "WHERE Donation_ID IN (SELECT Donation_ID FROM Donations WHERE Organization_ID = ?)" + order, u.orgId());
            case "Volunteer" -> db.rows(base + "WHERE Volunteer_ID = ?" + order, u.vid());
            default -> db.rows(base + order.trim());
        };
    }

    @PutMapping("/reservations/{id}/cancel")
    public ResponseEntity<Void> cancel(@PathVariable("id") int id, HttpSession s) {
        SessionUser u = guard.need(s, "Recipient", "Coordinator");
        if (u.role().equals("Recipient")) {
            Map<String, Object> r = db.first("SELECT Recipient_ID FROM Reservations WHERE Reservation_ID = ?", id);
            if (r == null) throw new ApiException(400, "Reservation not found");
            if (u.rid() == null || !u.rid().equals(intOrNull(r.get("Recipient_ID"))))
                throw new ApiException(403, "You can only cancel your own reservations");
        }
        db.call("{CALL sp_Cancel_Reservation(?)}", id);
        return ResponseEntity.noContent().build();
    }
}
