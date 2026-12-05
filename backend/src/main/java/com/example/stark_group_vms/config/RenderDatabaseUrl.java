package com.example.stark_group_vms.config;

import org.springframework.boot.EnvironmentPostProcessor;
import org.springframework.boot.SpringApplication;
import org.springframework.core.env.ConfigurableEnvironment;
import org.springframework.core.env.MapPropertySource;

import java.net.URI;
import java.net.URISyntaxException;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * Lets the application take a managed host's own connection string.
 *
 * <p>Render, Heroku and most managed PostgreSQL services publish one variable,
 * {@code DATABASE_URL}, in the form
 * {@code postgres://user:password@host:5432/database}. That is not a JDBC URL, so
 * Spring cannot use it as {@code spring.datasource.url}, and the usual answer is
 * to split it by hand into three environment variables. Doing it here instead
 * removes the transcription - and, more importantly, keeps working when the host
 * rotates the password, because the one variable is wired straight from the
 * database rather than copied out of it.
 *
 * <p>An explicitly set {@code DB_URL} always wins: a deployment that spells out
 * its own JDBC URL is making a deliberate choice, and this must not quietly
 * override it.
 *
 * <p>A malformed {@code DATABASE_URL} fails startup rather than being ignored.
 * Ignoring it would leave the datasource on its default and the first symptom
 * would be a connection refused to localhost, which says nothing about the real
 * mistake.
 */
public class RenderDatabaseUrl implements EnvironmentPostProcessor {

    /** The name this property source is added under, for diagnostics. */
    static final String SOURCE_NAME = "renderDatabaseUrl";

    @Override
    public void postProcessEnvironment(ConfigurableEnvironment environment,
                                       SpringApplication application) {
        String explicit = environment.getProperty("DB_URL");
        if (explicit != null && !explicit.isBlank()) {
            return;
        }

        String databaseUrl = environment.getProperty("DATABASE_URL");
        if (databaseUrl == null || databaseUrl.isBlank()) {
            return;
        }

        Map<String, Object> resolved = parse(databaseUrl.trim());
        // addFirst, so the placeholder in application-prod.properties is shadowed
        // rather than resolved - DB_URL is unset in this case and resolving it
        // would fail.
        environment.getPropertySources()
                .addFirst(new MapPropertySource(SOURCE_NAME, resolved));
    }

    /**
     * Turns one connection string into the three properties Spring wants.
     *
     * <p>Visible for testing: the parsing is the whole of the risk here, and it
     * is worth testing without standing up an application context.
     */
    static Map<String, Object> parse(String databaseUrl) {
        URI uri;
        try {
            uri = new URI(databaseUrl);
        } catch (URISyntaxException error) {
            throw new IllegalStateException(
                    "DATABASE_URL is not a valid URL. Expected something like "
                            + "postgres://user:password@host:5432/database", error);
        }

        String scheme = uri.getScheme();
        if (scheme == null
                || !(scheme.equals("postgres") || scheme.equals("postgresql")
                        || scheme.equals("jdbc"))) {
            throw new IllegalStateException(
                    "DATABASE_URL must start with postgres:// or postgresql://, not '"
                            + scheme + "://'");
        }

        String host = uri.getHost();
        String database = uri.getPath() == null ? "" : uri.getPath().replaceFirst("^/", "");
        if (host == null || host.isBlank() || database.isBlank()) {
            throw new IllegalStateException(
                    "DATABASE_URL is missing the host or the database name. Expected "
                            + "something like postgres://user:password@host:5432/database");
        }

        StringBuilder jdbc = new StringBuilder("jdbc:postgresql://").append(host);
        // Render's internal connection string carries no port, and the driver's
        // own default is the one to use when the host does not name one.
        if (uri.getPort() != -1) {
            jdbc.append(':').append(uri.getPort());
        }
        jdbc.append('/').append(database);
        // Anything the host put after the '?' - sslmode, most often - is its
        // instruction, not noise, so it travels on.
        if (uri.getQuery() != null && !uri.getQuery().isBlank()) {
            jdbc.append('?').append(uri.getQuery());
        }

        Map<String, Object> properties = new LinkedHashMap<>();
        properties.put("spring.datasource.url", jdbc.toString());

        String userInfo = uri.getUserInfo();
        if (userInfo != null && !userInfo.isBlank()) {
            int separator = userInfo.indexOf(':');
            if (separator < 0) {
                properties.put("spring.datasource.username", decode(userInfo));
            } else {
                properties.put("spring.datasource.username",
                        decode(userInfo.substring(0, separator)));
                properties.put("spring.datasource.password",
                        decode(userInfo.substring(separator + 1)));
            }
        }
        return properties;
    }

    /**
     * A generated password may contain characters that have to be escaped in a
     * URL; the datasource wants them back as they really are.
     */
    private static String decode(String value) {
        return java.net.URLDecoder.decode(value, java.nio.charset.StandardCharsets.UTF_8);
    }
}
