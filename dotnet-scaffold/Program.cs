using Unleash;
using Unleash.ClientFactory;

var unleashUrl = Environment.GetEnvironmentVariable("UNLEASH_URL");
var unleashApiKey = Environment.GetEnvironmentVariable("UNLEASH_API_KEY");
var toggleName = Environment.GetEnvironmentVariable("UNLEASH_TOGGLE_NAME") ?? "my-toggle";
var instanceTag = Environment.GetEnvironmentVariable("UNLEASH_INSTANCE_ID") ?? "dotnet-scaffold";
var clientId = Environment.GetEnvironmentVariable("UNLEASH_CLIENT_ID") ?? "streaming-sdk-poker";

if (string.IsNullOrWhiteSpace(unleashUrl) || string.IsNullOrWhiteSpace(unleashApiKey))
{
	Console.Error.WriteLine("Missing required env vars: UNLEASH_URL and/or UNLEASH_API_KEY");
	Environment.Exit(1);
	return;
}

var settings = new UnleashSettings
{
	AppName = "dotnet-scaffold",
	InstanceTag = instanceTag,
	UnleashApi = new Uri(unleashUrl),
	CustomHttpHeaders = new Dictionary<string, string>
	{
		["Authorization"] = unleashApiKey
	},
	ExperimentalUseStreaming = true
};

static void LogSdkEvent(string eventName, string detail)
{
	Console.WriteLine($"{DateTimeOffset.UtcNow:O} sdk_event={eventName} {detail}");
}

var unleashFactory = new UnleashClientFactory();
using var unleash = unleashFactory.CreateClient(settings, false, cfg =>
{
	cfg.ErrorEvent = evt =>
		LogSdkEvent("error", $"error_type={evt.ErrorType} error=\"{evt.Error}\"");
	cfg.TogglesUpdatedEvent = evt =>
		LogSdkEvent("toggles_updated", $"updated_on={evt.UpdatedOn:O}");
	cfg.ImpressionEvent = evt =>
		LogSdkEvent("impression", $"feature={evt.FeatureName} enabled={evt.Enabled}");
});

LogSdkEvent("started", "message=\"Unleash client constructed\"");

var context = new UnleashContext
{
	UserId = clientId,
	Properties = new Dictionary<string, string>
	{
		["clientId"] = clientId
	}
};

var cancellation = new CancellationTokenSource();
Console.CancelKeyPress += (_, e) =>
{
	e.Cancel = true;
	cancellation.Cancel();
};

Console.WriteLine($"Checking toggle '{toggleName}' every second with clientId '{clientId}'. Press Ctrl+C to stop.");

while (!cancellation.IsCancellationRequested)
{
	var enabled = unleash.IsEnabled(toggleName, context);
	Console.WriteLine($"{DateTimeOffset.UtcNow:O} {toggleName}={enabled}");

	try
	{
		await Task.Delay(TimeSpan.FromSeconds(1), cancellation.Token);
	}
	catch (TaskCanceledException)
	{
		break;
	}
}
