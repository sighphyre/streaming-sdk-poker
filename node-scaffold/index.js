import { startUnleash } from 'unleash-client';

//read from env
const UNLEASH_URL =  process.env.UNLEASH_URL;
const UNLEASH_API_KEY = process.env.UNLEASH_API_KEY
const UNLEASH_TOGGLE_NAME = process.env.UNLEASH_TOGGLE_NAME || 'my-toggle';
const INSTANCE_ID = process.env.UNLEASH_INSTANCE_ID || `node-scaffold-${process.pid}`;

const unleash = await startUnleash({
  url: UNLEASH_URL,
  appName: 'node-scaffold',
  experimentalMode: {
    type: 'streaming',
  },
  customHeaders: { Authorization: `${UNLEASH_API_KEY}` },
});

const enabled = unleash.isEnabled(UNLEASH_TOGGLE_NAME);

setInterval(() => {
  const enabled = unleash.isEnabled(UNLEASH_TOGGLE_NAME);
  console.log(`${new Date().toISOString()} ${UNLEASH_TOGGLE_NAME}=${enabled}`);
}, 1000);