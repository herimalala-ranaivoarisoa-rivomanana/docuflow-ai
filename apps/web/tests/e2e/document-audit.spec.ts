import { test, expect } from '@playwright/test';

test.describe('DocuFlow AI Dashboard', () => {
  test.beforeEach(async ({ page }) => {
    await page.goto('/');
    await page.waitForLoadState('networkidle');
  });

  test('should load dashboard with correct title', async ({ page }) => {
    await expect(page).toHaveTitle(/DocuFlow AI/);
    await expect(page.locator('h1')).toContainText('DocuFlow AI');
  });

  test('should display privacy mode toggle', async ({ page }) => {
    const privacyToggle = page.locator('input[type="checkbox"]');
    await expect(privacyToggle).toBeVisible();
    await expect(page.locator('text=High Privacy Mode')).toBeVisible();
    await expect(page.locator('text=PII Masking + Local Ollama')).toBeVisible();
  });

  test('should display file upload area', async ({ page }) => {
    await expect(page.locator('text=Upload Contract or Invoice (PDF)')).toBeVisible();
    await expect(page.locator('input[type="file"][accept="application/pdf"]')).toBeHidden();
  });

  test('should display audit pipeline steps', async ({ page }) => {
    await expect(page.locator('text=Vector Retrieval (pgvector)')).toBeVisible();
    await expect(page.locator('text=Structured JSON Extraction')).toBeVisible();
    await expect(page.locator('text=RAG Audit Synthesis')).toBeVisible();
  });

  test('should display prompt textarea', async ({ page }) => {
    const textarea = page.locator('textarea[placeholder="Enter audit instruction..."]');
    await expect(textarea).toBeVisible();
    await expect(textarea).toHaveValue(/Extract total amount/);
  });

  test('should disable Run Audit button without document', async ({ page }) => {
    const runButton = page.locator('button:has-text("Run Real-Time Audit")');
    await expect(runButton).toBeDisabled();
  });

  test('should upload PDF and enable Run Audit button', async ({ page }) => {
    // Create a simple PDF file for testing
    const pdfContent = '%PDF-1.4\n1 0 obj\n<</Type /Catalog /Pages 2 0 R>>\nendobj\n2 0 obj\n<</Type /Pages /Kids [3 0 R] /Count 1>>\nendobj\n3 0 obj\n<</Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R>>\nendobj\n4 0 obj\n<</Length 44>>\nstream\nBT /F1 12 Tf 100 700 Td (Test PDF) Tj ET\nendstream\nendobj\nxref\n0 5\n0000000000 65535 f \n0000000009 00000 n \n0000000058 00000 n \n0000000115 00000 n \n0000000216 00000 n \ntrailer\n<</Size 5 /Root 1 0 R>>\nstartxref\n310\n%%EOF';
    
    const fileInput = page.locator('input[type="file"][accept="application/pdf"]');
    
    await fileInput.setInputFiles({
      name: 'test-invoice.pdf',
      mimeType: 'application/pdf',
      buffer: Buffer.from(pdfContent),
    });
    
    // Wait for upload to complete
    await expect(page.locator('text=test-invoice.pdf')).toBeVisible({ timeout: 10000 });
    await expect(page.locator('text=chunks indexed in pgvector')).toBeVisible();
    
    // Run button should now be enabled
    const runButton = page.locator('button:has-text("Run Real-Time Audit")');
    await expect(runButton).toBeEnabled();
  });

  test('should display error for non-PDF files', async ({ page }) => {
    const fileInput = page.locator('input[type="file"][accept="application/pdf"]');
    
    await fileInput.setInputFiles({
      name: 'test.txt',
      mimeType: 'text/plain',
      buffer: Buffer.from('not a pdf'),
    });
    
    // Alert should appear (we can't easily test native alerts in Playwright without dialog handling)
    // But we can verify the file wasn't accepted
    await expect(page.locator('text=test.txt')).not.toBeVisible();
  });
});

test.describe('Audit Execution Flow', () => {
  test.beforeEach(async ({ page }) => {
    await page.goto('/');
    await page.waitForLoadState('networkidle');
    
    // Upload a test PDF
    const pdfContent = '%PDF-1.4\n1 0 obj\n<</Type /Catalog /Pages 2 0 R>>\nendobj\n2 0 obj\n<</Type /Pages /Kids [3 0 R] /Count 1>>\nendobj\n3 0 obj\n<</Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R>>\nendobj\n4 0 obj\n<</Length 44>>\nstream\nBT /F1 12 Tf 100 700 Td (Invoice total: 1500 EUR) Tj ET\nendstream\nendobj\nxref\n0 5\n0000000000 65535 f \n0000000009 00000 n \n0000000058 00000 n \n0000000115 00000 n \n0000000216 00000 n \ntrailer\n<</Size 5 /Root 1 0 R>>\nstartxref\n310\n%%EOF';
    
    const fileInput = page.locator('input[type="file"][accept="application/pdf"]');
    await fileInput.setInputFiles({
      name: 'invoice.pdf',
      mimeType: 'application/pdf',
      buffer: Buffer.from(pdfContent),
    });
    
    await expect(page.locator('text=invoice.pdf')).toBeVisible({ timeout: 10000 });
  });

  test('should execute audit and show streaming steps', async ({ page }) => {
    const runButton = page.locator('button:has-text("Run Real-Time Audit")');
    await runButton.click();
    
    // Should show loading spinner
    await expect(page.locator('[data-testid="loader"], .animate-spin')).toBeVisible();
    
    // Wait for first step to complete
    await expect(page.locator('text=Vector Retrieval (pgvector)')).toHaveClass(/bg-emerald-950/, { timeout: 30000 });
    
    // Wait for all steps to complete
    await expect(page.locator('text=Structured JSON Extraction')).toHaveClass(/bg-emerald-950/, { timeout: 60000 });
    await expect(page.locator('text=RAG Audit Synthesis')).toHaveClass(/bg-emerald-950/, { timeout: 90000 });
  });

  test('should display audit results panel after completion', async ({ page }) => {
    const runButton = page.locator('button:has-text("Run Real-Time Audit")');
    await runButton.click();
    
    // Wait for completion (up to 2 minutes)
    await expect(page.locator('text=JSON Output')).toBeVisible({ timeout: 120000 });
    await expect(page.locator('text=Audit Report')).toBeVisible();
    await expect(page.locator('text=RAG Sources')).toBeVisible();
  });
});

test.describe('Privacy Mode', () => {
  test('should toggle privacy mode', async ({ page }) => {
    await page.goto('/');
    await page.waitForLoadState('networkidle');
    
    const privacyToggle = page.locator('input[type="checkbox"]');
    await expect(privacyToggle).not.toBeChecked();
    
    await privacyToggle.click();
    await expect(privacyToggle).toBeChecked();
    
    await privacyToggle.click();
    await expect(privacyToggle).not.toBeChecked();
  });
});