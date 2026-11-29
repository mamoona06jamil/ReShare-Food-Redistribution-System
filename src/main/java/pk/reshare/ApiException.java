package pk.reshare;

/** An error with a message that is safe to show to the user. Becomes HTTP status + {"error": message}. */
public class ApiException extends RuntimeException {
    private final int status;

    public ApiException(int status, String message) {
        super(message);
        this.status = status;
    }

    public int status() {
        return status;
    }
}
