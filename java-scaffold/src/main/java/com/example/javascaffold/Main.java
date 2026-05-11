package com.example.javascaffold;

import io.getunleash.DefaultUnleash;
import io.getunleash.Unleash;
import io.getunleash.UnleashException;
import io.getunleash.UnleashContext;
import io.getunleash.event.ClientFeaturesResponse;
import io.getunleash.event.FeatureSet;
import io.getunleash.event.ToggleEvaluated;
import io.getunleash.event.UnleashReady;
import io.getunleash.event.UnleashSubscriber;
import io.getunleash.metric.ClientMetrics;
import io.getunleash.metric.ClientRegistration;
import io.getunleash.util.UnleashConfig;
import java.time.Instant;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicLong;
import java.util.concurrent.atomic.AtomicReference;

public class Main {
    public static void main(String[] args) throws InterruptedException {
        String unleashUrl = System.getenv("UNLEASH_URL");
        String unleashApiKey = System.getenv("UNLEASH_API_KEY");
        String toggleName = getOrDefault("UNLEASH_TOGGLE_NAME", "my-toggle");
        String backupFile = getOrDefault("JAVA_TARGET_BACKUP_FILE", "/tmp/unleash-java-scaffold-repo.json");
        String clientId = getOrDefault("UNLEASH_CLIENT_ID", "streaming-sdk-poker");
        String unleashMode = getOrDefault("JAVA_UNLEASH_MODE", "streaming").trim().toLowerCase();
        String instanceId = getOrDefault(
                "UNLEASH_INSTANCE_ID",
                "java-scaffold-" + ProcessHandle.current().pid());

        if (isBlank(unleashUrl) || isBlank(unleashApiKey)) {
            System.err.println("Missing required env vars: UNLEASH_URL and/or UNLEASH_API_KEY");
            System.exit(1);
        }

        if (!"streaming".equals(unleashMode) && !"polling".equals(unleashMode)) {
            System.err.println("JAVA_UNLEASH_MODE must be either 'streaming' or 'polling'");
            System.exit(1);
        }

        LoggingSubscriber subscriber = new LoggingSubscriber();
        UnleashConfig.Builder configBuilder = UnleashConfig.builder()
                .appName("java-scaffold")
                .instanceId(instanceId)
                .unleashAPI(unleashUrl)
                .apiKey(unleashApiKey)
                .backupFile(backupFile)
                .synchronousFetchOnInitialisation(true)
                .subscriber(subscriber);

        if ("streaming".equals(unleashMode)) {
            configBuilder.experimentalStreamingMode();
        }

        logSdkEvent(
                "config",
                "mode=" + unleashMode
                        + " backup_file=" + backupFile
                        + " client_id=" + clientId
                        + " instance_id=" + instanceId);

        UnleashConfig config = configBuilder.build();

        Unleash unleash = new DefaultUnleash(config);
        UnleashContext context = UnleashContext.builder()
                .userId(clientId)
                .addProperty("clientId", clientId)
                .build();
        AtomicBoolean running = new AtomicBoolean(true);

        Runtime.getRuntime().addShutdownHook(new Thread(() -> {
            running.set(false);
            unleash.shutdown();
        }));

        System.out.printf(
                "Checking toggle '%s' every second with clientId '%s'. Press Ctrl+C to stop.%n",
                toggleName,
                clientId);

        while (running.get()) {
            boolean enabled = unleash.isEnabled(toggleName, context);
            System.out.printf("%s %s=%s%n", Instant.now(), toggleName, enabled);
            subscriber.logStateIfDue(unleashMode, toggleName, enabled);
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

    private static void logSdkEvent(String event, String detail) {
        System.out.printf("%s sdk_event=%s %s%n", Instant.now(), event, detail);
    }

    private static class LoggingSubscriber implements UnleashSubscriber {
        private final AtomicReference<String> lastLifecycleEvent = new AtomicReference<>("none");
        private final AtomicReference<Instant> lastLifecycleAt = new AtomicReference<>(Instant.EPOCH);
        private final AtomicLong nextStateLogEpochSecond = new AtomicLong(0);

        @Override
        public void onError(UnleashException exception) {
            recordLifecycleEvent("error");
            logSdkEvent("error", "message=\"" + exception.getMessage() + "\"");
        }

        @Override
        public void onReady(UnleashReady ready) {
            recordLifecycleEvent("ready");
            logSdkEvent("ready", "message=\"Unleash is ready\"");
        }

        @Override
        public void togglesFetched(ClientFeaturesResponse response) {
            recordLifecycleEvent("toggles_fetched");
            int featureCount = response.getFeatures() == null ? 0 : response.getFeatures().size();
            logSdkEvent(
                    "toggles_fetched",
                    "status=" + response.getStatus()
                            + " http_status=" + response.getHttpStatusCode()
                            + " feature_count=" + featureCount);
        }

        @Override
        public void featuresBackedUp(FeatureSet featureSet) {
            recordLifecycleEvent("features_backed_up");
            logSdkEvent("features_backed_up", "feature_count=" + featureSet.getFeatures().size());
        }

        @Override
        public void featuresBackupRestored(FeatureSet featureSet) {
            recordLifecycleEvent("features_backup_restored");
            logSdkEvent("features_backup_restored", "feature_count=" + featureSet.getFeatures().size());
        }

        @Override
        public void clientMetrics(ClientMetrics metrics) {
            logSdkEvent("client_metrics", "bucket_present=" + (metrics.getBucket() != null));
        }

        @Override
        public void clientRegistered(ClientRegistration registration) {
            logSdkEvent(
                    "client_registered",
                    "app_name=" + registration.getAppName()
                            + " interval=" + registration.getInterval()
                            + " strategies=" + registration.getStrategies().size());
        }

        @Override
        public void toggleEvaluated(ToggleEvaluated event) {
            logSdkEvent(
                    "toggle_evaluated",
                    "toggle=" + event.getToggleName() + " enabled=" + event.isEnabled());
        }

        private void recordLifecycleEvent(String eventName) {
            lastLifecycleEvent.set(eventName);
            lastLifecycleAt.set(Instant.now());
        }

        void logStateIfDue(String mode, String toggleName, boolean enabled) {
            long now = Instant.now().getEpochSecond();
            long dueAt = nextStateLogEpochSecond.get();
            if (now < dueAt || !nextStateLogEpochSecond.compareAndSet(dueAt, now + 10)) {
                return;
            }

            logSdkEvent(
                    "state",
                    "mode=" + mode
                            + " toggle=" + toggleName
                            + " enabled=" + enabled
                            + " last_lifecycle_event=" + lastLifecycleEvent.get()
                            + " last_lifecycle_at=" + lastLifecycleAt.get());
        }
    }
}
