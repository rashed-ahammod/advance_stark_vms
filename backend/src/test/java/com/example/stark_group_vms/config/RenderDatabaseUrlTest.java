package com.example.stark_group_vms.config;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.boot.SpringApplication;
import org.springframework.mock.env.MockEnvironment;

import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

/**
 * The managed host's connection string, turned into the three properties Spring
 * wants. This is the only piece of deployment wiring with logic in it, so it is
 * the piece worth testing.
 */
class RenderDatabaseUrlTest {

    private final RenderDatabaseUrl processor = new RenderDatabaseUrl();

    @Test
    @DisplayName("a host's connection string becomes a JDBC url and a credential pair")
    void convertsConnectionString() {
        Map<String, Object> properties = RenderDatabaseUrl.parse(
                "postgres://vms_user:s3cret@dpg-abc123-a.singapore-postgres.render.com:5432/vms");

        assertThat(properties)
                .containsEntry("spring.datasource.url",
                        "jdbc:postgresql://dpg-abc123-a.singapore-postgres.render.com:5432/vms")
                .containsEntry("spring.datasource.username", "vms_user")
                .containsEntry("spring.datasource.password", "s3cret");
    }

    @Test
    @DisplayName("postgresql:// is accepted as well as postgres://")
    void acceptsEitherScheme() {
        assertThat(RenderDatabaseUrl.parse("postgresql://u:p@host:5432/db"))
                .containsEntry("spring.datasource.url", "jdbc:postgresql://host:5432/db");
    }

    @Test
    @DisplayName("a connection string with no port leaves the driver its default")
    void portIsOptional() {
        // Render's internal connection string names no port.
        assertThat(RenderDatabaseUrl.parse("postgres://u:p@dpg-abc123-a/vms"))
                .containsEntry("spring.datasource.url", "jdbc:postgresql://dpg-abc123-a/vms");
    }

    @Test
    @DisplayName("what the host put after the '?' travels on")
    void keepsQueryString() {
        assertThat(RenderDatabaseUrl.parse("postgres://u:p@host/db?sslmode=require"))
                .containsEntry("spring.datasource.url",
                        "jdbc:postgresql://host/db?sslmode=require");
    }

    @Test
    @DisplayName("an escaped password is handed over as it really is")
    void decodesCredentials() {
        // A generated password may contain characters that must be escaped in a
        // URL; the datasource needs the real ones.
        assertThat(RenderDatabaseUrl.parse("postgres://u%40s:p%3As%2Fs@host/db"))
                .containsEntry("spring.datasource.username", "u@s")
                .containsEntry("spring.datasource.password", "p:s/s");
    }

    @Test
    @DisplayName("a connection string with no credentials sets none")
    void credentialsAreOptional() {
        assertThat(RenderDatabaseUrl.parse("postgres://host/db"))
                .containsOnlyKeys("spring.datasource.url");
    }

    @Test
    @DisplayName("a missing database name is refused, rather than guessed at")
    void refusesMissingDatabase() {
        assertThatThrownBy(() -> RenderDatabaseUrl.parse("postgres://u:p@host"))
                .isInstanceOf(IllegalStateException.class)
                .hasMessageContaining("missing the host or the database name");
    }

    @Test
    @DisplayName("a url for another kind of database is refused by name")
    void refusesOtherSchemes() {
        assertThatThrownBy(() -> RenderDatabaseUrl.parse("mysql://u:p@host/db"))
                .isInstanceOf(IllegalStateException.class)
                .hasMessageContaining("must start with postgres://");
    }

    @Test
    @DisplayName("the datasource is wired from DATABASE_URL when DB_URL is unset")
    void wiresFromDatabaseUrl() {
        MockEnvironment environment = new MockEnvironment()
                .withProperty("DATABASE_URL", "postgres://u:p@host:5432/db");

        processor.postProcessEnvironment(environment, new SpringApplication());

        assertThat(environment.getProperty("spring.datasource.url"))
                .isEqualTo("jdbc:postgresql://host:5432/db");
        assertThat(environment.getProperty("spring.datasource.username")).isEqualTo("u");
    }

    @Test
    @DisplayName("an explicit DB_URL wins, because it was spelled out on purpose")
    void explicitDbUrlWins() {
        MockEnvironment environment = new MockEnvironment()
                .withProperty("DB_URL", "jdbc:postgresql://chosen-host/chosen")
                .withProperty("DATABASE_URL", "postgres://u:p@other-host/other");

        processor.postProcessEnvironment(environment, new SpringApplication());

        assertThat(environment.getPropertySources().contains(RenderDatabaseUrl.SOURCE_NAME))
                .isFalse();
    }

    @Test
    @DisplayName("with neither variable set, nothing is touched")
    void doesNothingWithoutEitherVariable() {
        MockEnvironment environment = new MockEnvironment();

        processor.postProcessEnvironment(environment, new SpringApplication());

        assertThat(environment.getPropertySources().contains(RenderDatabaseUrl.SOURCE_NAME))
                .isFalse();
    }

    @Test
    @DisplayName("a malformed DATABASE_URL stops startup instead of falling back")
    void malformedUrlFailsStartup() {
        MockEnvironment environment = new MockEnvironment()
                .withProperty("DATABASE_URL", "not a url at all");

        // Falling back would surface later as "connection refused to localhost",
        // which says nothing about the real mistake.
        assertThatThrownBy(() -> processor.postProcessEnvironment(environment,
                new SpringApplication()))
                .isInstanceOf(IllegalStateException.class);
    }
}
