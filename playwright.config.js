const { defineConfig, devices } = require('@playwright/test');

module.exports = defineConfig({
  testDir: './test',
  timeout: 60000,
  expect: { timeout: 15000 },
  fullyParallel: false,
  workers: 1,
  reporter: [['list']],
  use: {
    baseURL: 'http://127.0.0.1:4175',
    ...devices['iPhone 13'],
    browserName: 'webkit',
    locale: 'en-US',
    screenshot: 'off',
    trace: 'off'
  },
  webServer: {
    command: 'python3 -m http.server 4175 --directory WonderAssistant/WebApp',
    url: 'http://127.0.0.1:4175',
    reuseExistingServer: false,
    timeout: 15000
  },
  projects: [
    { name: 'iphone-webkit', use: { ...devices['iPhone 13'], browserName: 'webkit' } }
  ]
});
