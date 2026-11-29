package pk.reshare;

import java.math.BigDecimal;

/** Small input-validation helpers. */
final class Util {
    private Util() {
    }

    static String clean(Object o) {
        return o == null ? "" : o.toString().trim();
    }

    static String nul(String s) {
        return s == null || s.isEmpty() ? null : s;
    }

    static Integer intOrNull(Object o) {
        return o == null ? null : ((Number) o).intValue();
    }

    static int integer(Object o, String label) {
        try {
            return Integer.parseInt(clean(o));
        } catch (NumberFormatException e) {
            throw new ApiException(400, label + " is not valid");
        }
    }

    static BigDecimal decimal(Object o, String label, boolean allowZero) {
        BigDecimal d;
        try {
            d = new BigDecimal(clean(o));
        } catch (NumberFormatException e) {
            throw new ApiException(400, label + " must be a number");
        }
        if (d.stripTrailingZeros().scale() > 2) throw new ApiException(400, label + " can have at most 2 decimal places");
        if (d.signum() < 0 || (d.signum() == 0 && !allowZero))
            throw new ApiException(400, label + (allowZero ? " cannot be negative" : " must be greater than zero"));
        if (d.compareTo(new BigDecimal("99999999.99")) > 0) throw new ApiException(400, label + " is too large");
        return d;
    }

    static void max(String label, String v, int n) {
        if (v.length() > n) throw new ApiException(400, label + " is too long (maximum " + n + " characters)");
    }

    static String required(String label, Object o, int max) {
        String v = clean(o);
        if (v.isEmpty()) throw new ApiException(400, label + " is required");
        max(label, v, max);
        return v;
    }
}
