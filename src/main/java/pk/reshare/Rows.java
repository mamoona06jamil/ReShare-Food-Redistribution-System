package pk.reshare;

import java.sql.Timestamp;
import java.time.LocalDateTime;
import java.time.OffsetDateTime;
import java.time.ZoneId;
import java.time.format.DateTimeParseException;
import java.util.LinkedHashMap;
import java.util.Map;

/** Date and row helpers. DATETIME columns have no timezone, so everything is read and written in ZONE. */
public final class Rows {
    public static final ZoneId ZONE = ZoneId.of("Asia/Karachi");

    private Rows() {
    }

    /** Copies a row and turns dates into ISO strings with an offset (2026-11-07T14:30:00+05:00). */
    public static Map<String, Object> fix(Map<String, Object> in) {
        Map<String, Object> out = new LinkedHashMap<>();
        in.forEach((k, v) -> out.put(k, convert(v)));
        return out;
    }

    private static Object convert(Object v) {
        if (v instanceof LocalDateTime t) return t.atZone(ZONE).toOffsetDateTime();
        if (v instanceof Timestamp t) return t.toInstant().atZone(ZONE).toOffsetDateTime();
        return v;
    }

    /** Parses the ISO string the page sends (usually UTC, ending in Z) into a local DATETIME value. */
    public static LocalDateTime parse(Object iso, String label) {
        try {
            return OffsetDateTime.parse(String.valueOf(iso)).atZoneSameInstant(ZONE).toLocalDateTime();
        } catch (DateTimeParseException e) {
            throw new ApiException(400, label + " is not a valid date and time");
        }
    }

    public static LocalDateTime now() {
        return LocalDateTime.now(ZONE);
    }

    public static boolean truthy(Object v) {
        return Boolean.TRUE.equals(v) || (v instanceof Number n && n.intValue() == 1);
    }
}
