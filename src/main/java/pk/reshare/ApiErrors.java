package pk.reshare;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DataAccessException;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.web.ErrorResponse;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.method.annotation.MethodArgumentTypeMismatchException;

import java.sql.SQLException;
import java.util.Map;

/** Turns every failure into the {"error": "..."} JSON the page shows in its toast. */
@RestControllerAdvice
public class ApiErrors {
    private static final Logger log = LoggerFactory.getLogger(ApiErrors.class);

    private static ResponseEntity<Map<String, String>> body(int status, String message) {
        return ResponseEntity.status(status).body(Map.of("error", message));
    }

    private static SQLException sql(Throwable t) {
        for (; t != null; t = t.getCause()) if (t instanceof SQLException s) return s;
        return null;
    }

    @ExceptionHandler(ApiException.class)
    ResponseEntity<Map<String, String>> api(ApiException e) {
        return body(e.status(), e.getMessage());
    }

    @ExceptionHandler(DuplicateKeyException.class)
    ResponseEntity<Map<String, String>> duplicate(DuplicateKeyException e) {
        return body(400, "That value already exists");
    }

    @ExceptionHandler(DataAccessException.class)
    ResponseEntity<Map<String, String>> database(DataAccessException e) {
        SQLException s = sql(e);
        // SIGNAL SQLSTATE '45000' in the stored procedures: the message is meant for the user.
        if (s != null && "45000".equals(s.getSQLState())) return body(400, s.getMessage());
        if (s != null && s.getErrorCode() == 3819) return body(400, "A value is outside the allowed range");
        if (e instanceof DataIntegrityViolationException) return body(400, "This conflicts with existing data");
        log.error("Database error", e);
        return body(500, "Something went wrong on the server");
    }

    @ExceptionHandler({HttpMessageNotReadableException.class, MethodArgumentTypeMismatchException.class})
    ResponseEntity<Map<String, String>> badRequest(Exception e) {
        return body(400, "The request was not valid");
    }

    @ExceptionHandler(Exception.class)
    ResponseEntity<Map<String, String>> other(Exception e) {
        if (e instanceof ErrorResponse er) return body(er.getStatusCode().value(), "Request failed");
        log.error("Unexpected error", e);
        return body(500, "Something went wrong on the server");
    }
}
