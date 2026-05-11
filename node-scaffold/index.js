import { startUnleash } from 'unleash-client';

//read from env
const UNLEASH_URL =  process.env.UNLEASH_URL;
const UNLEASH_API_KEY = process.env.UNLEASH_API_KEY
const UNLEASH_TOGGLE_NAME = process.env.UNLEASH_TOGGLE_NAME || 'my-toggle';
const INSTANCE_ID = process.env.UNLEASH_INSTANCE_ID || `node-scaffold-${process.pid}`;
const BACKUP_PATH = process.env.NODE_BACKUP_PATH;
const CLIENT_ID = process.env.UNLEASH_CLIENT_ID || 'streaming-sdk-poker';
const context = {
  userId: CLIENT_ID,
  clientId: CLIENT_ID,
  properties: {
    clientId: CLIENT_ID,
  },
};

const unleash = await startUnleash({
  url: UNLEASH_URL,
  appName: 'node-scaffold',
  instanceId: INSTANCE_ID,
  backupPath: BACKUP_PATH,
  experimentalMode: {
    type: 'streaming',
  },
  customHeaders: { Authorization: `${UNLEASH_API_KEY}` },
});

const logSdkEvent = (event, details = '') => {
  const suffix = details ? ` ${details}` : '';
  console.log(`${new Date().toISOString()} sdk_event=${event}${suffix}`);
};

[
  'ready',
  'synchronized',
  'registered',
  'changed',
  'unchanged',
  'sent',
  'warn',
  'error',
].forEach((event) => {
  unleash.on(event, (payload) => {
    const details = payload instanceof Error
      ? `message="${payload.message}"`
      : payload === undefined
        ? ''
        : `payload=${JSON.stringify(payload)}`;
    logSdkEvent(event, details);
  });
});

unleash.on('count', (name, enabled) => {
  logSdkEvent('count', `toggle=${name} enabled=${enabled}`);
});

unleash.on('impression', (event) => {
  logSdkEvent('impression', `payload=${JSON.stringify(event)}`);
});

logSdkEvent('started', 'message="startUnleash resolved"');

console.log(`Checking toggle '${UNLEASH_TOGGLE_NAME}' every second with clientId '${CLIENT_ID}'.`);

setInterval(() => {
  const enabled = unleash.isEnabled(UNLEASH_TOGGLE_NAME, context);
  console.log(`${new Date().toISOString()} ${UNLEASH_TOGGLE_NAME}=${enabled}`);
}, 1000);
