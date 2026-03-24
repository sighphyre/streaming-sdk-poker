using Unleash;

var unleashUrl = Environment.GetEnvironmentVariable("UNLEASH_URL");
var unleashApiKey = Environment.GetEnvironmentVariable("UNLEASH_API_KEY");
var toggleName = Environment.GetEnvironmentVariable("UNLEASH_TOGGLE_NAME") ?? "my-toggle";

if (string.IsNullOrWhiteSpace(unleashUrl) || string.IsNullOrWhiteSpace(unleashApiKey))
{
	Console.Error.WriteLine("Missing required env vars: UNLEASH_URL and/or UNLEASH_API_KEY");
	Environment.Exit(1);
	return;
}

using var unleash = new DefaultUnleash(new UnleashSettings
{
	AppName = "dotnet-scaffold",
	UnleashApi = new Uri(unleashUrl),
	CustomHttpHeaders = new Dictionary<string, string>
	{
		["Authorization"] = unleashApiKey
	},
	ExperimentalUseStreaming = true
});

var cancellation = new CancellationTokenSource();
Console.CancelKeyPress += (_, e) =>
{
	e.Cancel = true;
	cancellation.Cancel();
};

Console.WriteLine($"Checking toggle '{toggleName}' every second. Press Ctrl+C to stop.");

while (!cancellation.IsCancellationRequested)
{
	var enabled = unleash.IsEnabled(toggleName);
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
