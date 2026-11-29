package pk.reshare;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.support.GeneratedKeyHolder;
import org.springframework.jdbc.support.KeyHolder;
import org.springframework.stereotype.Component;

import java.sql.CallableStatement;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.Statement;
import java.sql.Types;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Objects;

/**
 * Thin wrapper over JdbcTemplate.
 * IMPORTANT: do not call the stored procedures from inside @Transactional or a TransactionTemplate.
 * Each procedure runs SET TRANSACTION ISOLATION LEVEL and START TRANSACTION itself.
 */
@Component
public class Db {
    private final JdbcTemplate jdbc;

    public Db(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public List<Map<String, Object>> rows(String sql, Object... args) {
        List<Map<String, Object>> out = new ArrayList<>();
        for (Map<String, Object> r : jdbc.queryForList(sql, args)) out.add(Rows.fix(r));
        return out;
    }

    /** First row, or null when there is none. */
    public Map<String, Object> first(String sql, Object... args) {
        List<Map<String, Object>> r = rows(sql, args);
        return r.isEmpty() ? null : r.get(0);
    }

    public LocalDateTime time(String sql, Object... args) {
        List<LocalDateTime> r = jdbc.query(sql, (rs, i) -> rs.getObject(1, LocalDateTime.class), args);
        return r.isEmpty() ? null : r.get(0);
    }

    public int update(String sql, Object... args) {
        return jdbc.update(sql, args);
    }

    /** INSERT that returns the new auto-increment ID. */
    public int insert(String sql, Object... args) {
        KeyHolder kh = new GeneratedKeyHolder();
        jdbc.update(con -> {
            PreparedStatement ps = con.prepareStatement(sql, Statement.RETURN_GENERATED_KEYS);
            for (int i = 0; i < args.length; i++) ps.setObject(i + 1, args[i]);
            return ps;
        }, kh);
        return Objects.requireNonNull(kh.getKey()).intValue();
    }

    /** CALL a stored procedure that has only IN parameters: call("{CALL sp_Cancel_Reservation(?)}", id). */
    public void call(String sql, Object... args) {
        jdbc.execute((Connection c) -> {
            try (CallableStatement cs = c.prepareCall(sql)) {
                for (int i = 0; i < args.length; i++) cs.setObject(i + 1, args[i]);
                cs.execute();
            }
            return null;
        });
    }

    /** CALL a procedure whose LAST parameter is an INT OUT parameter, and return that value. */
    public int callOut(String sql, Object... in) {
        return jdbc.execute((Connection c) -> {
            try (CallableStatement cs = c.prepareCall(sql)) {
                for (int i = 0; i < in.length; i++) cs.setObject(i + 1, in[i]);
                cs.registerOutParameter(in.length + 1, Types.INTEGER);
                cs.execute();
                return cs.getInt(in.length + 1);
            }
        });
    }
}
