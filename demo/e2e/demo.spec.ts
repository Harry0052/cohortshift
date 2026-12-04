import AxeBuilder from '@axe-core/playwright';
import { expect, test } from '@playwright/test';

test('loads cleanly, self-contained, with a build stamp and provenance', async ({ page, baseURL }) => {
  const errors: string[] = [];
  const foreign: string[] = [];
  const origin = new URL(baseURL ?? '').origin;
  page.on('console', (message) => {
    if (message.type() === 'error') errors.push(message.text());
  });
  page.on('pageerror', (error) => errors.push(String(error)));
  page.on('requestfailed', (request) => errors.push(`request failed: ${request.url()}`));
  page.on('request', (request) => {
    const url = new URL(request.url());
    if (url.protocol.startsWith('http') && url.origin !== origin) foreign.push(request.url());
  });

  await page.goto('./');
  await expect(page.locator('h1')).toBeVisible();
  await expect(page.locator('footer')).toContainText(/commit [0-9a-f]{7}/);
  await expect(page.locator('footer')).toContainText('License');

  const version = await (await page.request.get('./version.json')).json();
  expect(version.commit).toMatch(/^[0-9a-f]{40}$/);

  await expect(page.locator('body')).not.toContainText('TODO');
  expect(errors, 'console errors and failed requests').toEqual([]);
  expect(foreign, 'requests to other origins').toEqual([]);
});

test('core feature works on the real NHANES data', async ({ page }) => {
  await page.goto('./');
  // Default: stage 2 hypertension, White adults (unweighted sample) against all U.S. adults (weighted).
  await expect(page.getByTestId('age-gap')).toHaveText('+11.9 pp');
  await expect(page.getByTestId('severe-gap')).toHaveText('+2.0 pp');
  await expect(page.getByTestId('coverage')).toHaveText('4 of 8');
  await expect(page.locator('tr[data-evidence=bounded]')).toHaveCount(4);
  await expect(page.getByTestId('analysis')).toContainText('11.9 points higher');

  // Publishing the joint tables turns every intersection into an observed count.
  await page.getByText('Published', { exact: true }).click();
  await expect(page.getByTestId('coverage')).toHaveText('8 of 8');
  await expect(page.locator('tr[data-evidence=identified]')).toHaveCount(4);
  await expect(page.locator('tr[data-evidence=identified]').first()).toContainText('+8.1');
  await expect(page.locator('tr[data-evidence=identified]').nth(1)).toContainText('+3.8');
  // The marginal gaps do not depend on the joint tables.
  await expect(page.getByTestId('age-gap')).toHaveText('+11.9 pp');

  // Another severity definition uses its own complete cases (obesity: BMI measured).
  await page.getByText('Class II or III obesity', { exact: true }).click();
  await expect(page.getByTestId('severe-gap')).toHaveText('+0.2 pp');
  await expect(page.getByTestId('age-gap')).toHaveText('+11.7 pp');
});

test('a custom target mix is run through the engine grid and exported', async ({ page }) => {
  await page.goto('./');
  await page.getByLabel('Target population (survey-weighted)').selectOption('custom');
  await expect(page.getByTestId('custom-controls')).toBeVisible();
  await page.getByLabel('Target share aged 65+').fill('30');
  await expect(page.getByTestId('age-gap')).toContainText('pp');
  const before = await page.getByTestId('age-gap').textContent();
  await page.getByLabel('Target share aged 65+').fill('70');
  await expect(page.getByTestId('age-gap')).not.toHaveText(before ?? '');
  const download = page.waitForEvent('download');
  await page.getByRole('button', { name: /Download assumptions and evidence/ }).click();
  const file = await download;
  expect(file.suggestedFilename()).toBe('cohortshift-assumptions.csv');
});

test('has no detectable accessibility violations and is keyboard operable', async ({ page }) => {
  await page.goto('./');
  await page.getByTestId('age-gap').waitFor();
  const light = await new AxeBuilder({ page }).analyze();
  expect(light.violations.map((v) => `${v.id}: ${v.nodes.length}`)).toEqual([]);
  await page.getByRole('button', { name: /dark theme/i }).click();
  const dark = await new AxeBuilder({ page }).analyze();
  expect(dark.violations.map((v) => `${v.id}: ${v.nodes.length}`)).toEqual([]);
  // Keyboard: focus the Published radio and select it with the arrow key.
  await page.getByLabel('Withheld').focus();
  await page.keyboard.press('ArrowRight');
  await expect(page.getByTestId('coverage')).toHaveText('8 of 8');
});

test('usable at phone width', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto('./');
  const overflow = await page.evaluate(
    () => document.documentElement.scrollWidth - document.documentElement.clientWidth,
  );
  expect(overflow, 'horizontal overflow in px').toBeLessThanOrEqual(1);
});

test('still renders when the browser blocks storage', async ({ page }) => {
  await page.addInitScript(() => {
    Object.defineProperty(window, 'localStorage', {
      get() {
        throw new DOMException('Access is denied for this document.', 'SecurityError');
      },
    });
  });
  await page.goto('./');
  await expect(page.locator('h1')).toBeVisible();
  await page.getByRole('button', { name: /theme/i }).click();
  await expect(page.locator('html')).toHaveAttribute('data-theme', /^(light|dark)$/);
});
