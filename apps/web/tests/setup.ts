import '@testing-library/jest-dom';
import { TextEncoder, TextDecoder } from 'util';

global.TextEncoder = TextEncoder;
global.TextDecoder = TextDecoder;

Object.defineProperty(window, 'EventSource', {
  writable: true,
  value: class MockEventSource {
    onmessage: ((event: MessageEvent) => void) | null = null;
    onerror: ((event: Event) => void) | null = null;
    readyState = 0;
    url = '';
    
    constructor(url: string) {
      this.url = url;
      setTimeout(() => {
        this.readyState = 1;
      }, 0);
    }
    
    close() {
      this.readyState = 2;
    }
    
    addEventListener(type: string, listener: EventListener) {
      if (type === 'message') {
        this.onmessage = listener as (event: MessageEvent) => void;
      } else if (type === 'error') {
        this.onerror = listener as (event: Event) => void;
      }
    }
    
    removeEventListener() {}
  },
});

jest.mock('next/navigation', () => ({
  useRouter() {
    return {
      push: jest.fn(),
      replace: jest.fn(),
      prefetch: jest.fn(),
      back: jest.fn(),
    };
  },
  usePathname() {
    return '/';
  },
  useSearchParams() {
    return new URLSearchParams();
  },
}));

jest.mock('lucide-react', () => ({
  FileText: () => <svg data-testid="file-text" />,
  ShieldCheck: () => <svg data-testid="shield-check" />,
  Sparkles: () => <svg data-testid="sparkles" />,
  CheckCircle2: () => <svg data-testid="check-circle" />,
  Loader2: () => <svg data-testid="loader" />,
  Activity: () => <svg data-testid="activity" />,
  AlertTriangle: () => <svg data-testid="alert-triangle" />,
}));