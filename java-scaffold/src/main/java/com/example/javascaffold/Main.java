package com.example.javascaffold;

import io.getunleash.DefaultUnleash;
import io.getunleash.Unleash;
import io.getunleash.util.UnleashConfig;
import java.time.Instant;
import java.util.concurrent.atomic.AtomicBoolean;

public class Main {
    public static void main(String[] args) throws InterruptedException {
        String unleashUrl = System.getenv("UNLEASH_URL");
        String unleashApiKey = System.getenv("UNLEASH_API_KEY");
    String toggleName = getOrDefault("UNLEASH_TOGGLE_NAME", "my-toggle");
        String instanceId = getOrDefault(
                "UNLEASH_INSTANCE_ID",
                "java-scaffold-" + ProcessHandle.current().pid());

        if (isBlank(unleashUrl) || isBlank(unleashApiKey)) {
            System.err.println("Missing required env vars: UNLEASH_URL and/or UNLEASH_API_KEY");
            System.exit(1);
        }

        UnleashConfig config = UnleashConfig.builder()
                .appName("java-scaffold")
                .instanceId(instanceId)
                .unleashAPI(unleashUrl)
                .apiKey(unleashApiKey)
                .experimentalStreamingMode()
                .synchronousFetchOnInitialisation(true)
                .build();

        Unleash unleash = new DefaultUnleash(config);
        AtomicBoolean running = new AtomicBoolean(true);

        Runtime.getRuntime().addShutdownHook(new Thread(() -> {
            running.set(false);
            unleash.shutdown();
        }));

        System.out.printf("Checking toggle '%s' every second. Press Ctrl+C to stop.%n", toggleName);

        while (running.get()) {
            boolean enabled = unleash.isEnabled(toggleName);
            System.out.printf("%s %s=%s%n", Instant.now(), toggleName, enabled);
            Thread.sleep(1000);
        }
    }

    private static String getOrDefault(String key, String fallback) {
        String value = System.getenv(key);
        return isBlank(value) ? fallback : value;
    }

    private static boolean isBlank(String value) {
        return value == null || value.trim().isEmpty();
    }
}
