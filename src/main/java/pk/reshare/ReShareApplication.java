package pk.reshare;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

import java.util.TimeZone;

@SpringBootApplication
public class ReShareApplication {
    public static void main(String[] args) {
        // One timezone for the JVM, the JDBC connection (see application.properties) and the JSON output.
        TimeZone.setDefault(TimeZone.getTimeZone(Rows.ZONE));
        SpringApplication.run(ReShareApplication.class, args);
    }
}
