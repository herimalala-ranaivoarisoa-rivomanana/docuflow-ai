import React from 'react';
import { render, screen, waitFor, act } from '@testing-library/react';
import { useAgentStream } from '@/hooks/useAgentStream';

const mockEventSource = jest.fn().mockImplementation(() => ({
  onmessage: null,
  onerror: null,
  close: jest.fn(),
  readyState: 1,
}));

global.EventSource = mockEventSource as any;

const TestComponent = ({ onStateChange }: { onStateChange: (state: ReturnType<typeof useAgentStream>) => void }) => {
  const state = useAgentStream();
  React.useEffect(() => {
    onStateChange(state);
  }, [state, onStateChange]);
  
  return (
    <div>
      <span data-testid="streaming">{state.isStreaming ? 'streaming' : 'idle'}</span>
      <span data-testid="step">{state.currentStep || 'none'}</span>
      <span data-testid="completed-steps">{state.completedSteps.join(',')}</span>
      <span data-testid="chunks-count">{state.chunks.length}</span>
      <span data-testid="error">{state.error || 'none'}</span>
      <button
        data-testid="start-audit"
        onClick={() => state.startAudit('doc-123', 'test prompt')}
        disabled={state.isStreaming}
      >
        Start Audit
      </button>
    </div>
  );
};

describe('useAgentStream', () => {
  beforeEach(() => {
    jest.clearAllMocks();
    mockEventSource.mockClear();
  });
  
  it('returns initial state correctly', () => {
    const handleStateChange = jest.fn();
    render(<TestComponent onStateChange={handleStateChange} />);
    
    expect(screen.getByTestId('streaming').textContent).toBe('idle');
    expect(screen.getByTestId('step').textContent).toBe('none');
    expect(screen.getByTestId('completed-steps').textContent).toBe('');
    expect(screen.getByTestId('chunks-count').textContent).toBe('0');
    expect(screen.getByTestId('error').textContent).toBe('none');
  });
  
  it('starts streaming and updates state on events', async () => {
    const handleStateChange = jest.fn();
    render(<TestComponent onStateChange={handleStateChange} />);
    
    const startButton = screen.getByTestId('start-audit');
    fireEvent.click(startButton);
    
    await waitFor(() => {
      expect(screen.getByTestId('streaming').textContent).toBe('streaming');
      expect(screen.getByTestId('step').textContent).toBe('retrieve');
    });
    
    // Simulate first event - retrieve
    const eventSourceInstance = mockEventSource.mock.results[0].value;
    act(() => {
      eventSourceInstance.onmessage?.({
        data: JSON.stringify({
          step: 'retrieve',
          data: {
            retrieved_chunks: [
              { chunk_id: 'c1', content: 'Test content', page_number: 1, similarity: 0.9 },
            ],
          },
        }),
      } as MessageEvent);
    });
    
    await waitFor(() => {
      expect(screen.getByTestId('chunks-count').textContent).toBe('1');
      expect(screen.getByTestId('completed-steps').textContent).toContain('retrieve');
    });
    
    // Simulate second event - extract_structured
    act(() => {
      eventSourceInstance.onmessage?.({
        data: JSON.stringify({
          step: 'extract_structured',
          data: {
            structured_data: {
              total_amount: 1000,
              currency: 'EUR',
              anomalies_detected: [],
              requires_human_review: false,
            },
          },
        }),
      } as MessageEvent);
    });
    
    await waitFor(() => {
      expect(screen.getByTestId('completed-steps').textContent).toContain('extract_structured');
    });
    
    // Simulate third event - synthesize_audit
    act(() => {
      eventSourceInstance.onmessage?.({
        data: JSON.stringify({
          step: 'synthesize_audit',
          data: {
            summary: 'Audit completed successfully',
          },
        }),
      } as MessageEvent);
    });
    
    await waitFor(() => {
      expect(screen.getByTestId('completed-steps').textContent).toContain('synthesize_audit');
    });
    
    // Simulate completion
    act(() => {
      eventSourceInstance.onmessage?.({
        data: JSON.stringify({
          step: 'completed',
          latency_seconds: 3.5,
        }),
      } as MessageEvent);
    });
    
    await waitFor(() => {
      expect(screen.getByTestId('streaming').textContent).toBe('idle');
      expect(screen.getByTestId('step').textContent).toBe('completed');
    });
  });
  
  it('handles error event', async () => {
    const handleStateChange = jest.fn();
    render(<TestComponent onStateChange={handleStateChange} />);
    
    const startButton = screen.getByTestId('start-audit');
    fireEvent.click(startButton);
    
    await waitFor(() => {
      expect(screen.getByTestId('streaming').textContent).toBe('streaming');
    });
    
    const eventSourceInstance = mockEventSource.mock.results[0].value;
    act(() => {
      eventSourceInstance.onmessage?.({
        data: JSON.stringify({
          step: 'error',
          message: 'Something went wrong',
        }),
      } as MessageEvent);
    });
    
    await waitFor(() => {
      expect(screen.getByTestId('streaming').textContent).toBe('idle');
      expect(screen.getByTestId('error').textContent).toBe('Something went wrong');
    });
  });
  
  it('handles connection error', async () => {
    const handleStateChange = jest.fn();
    render(<TestComponent onStateChange={handleStateChange} />);
    
    const startButton = screen.getByTestId('start-audit');
    fireEvent.click(startButton);
    
    await waitFor(() => {
      expect(screen.getByTestId('streaming').textContent).toBe('streaming');
    });
    
    const eventSourceInstance = mockEventSource.mock.results[0].value;
    act(() => {
      eventSourceInstance.onerror?.(new Event('error'));
    });
    
    await waitFor(() => {
      expect(screen.getByTestId('streaming').textContent).toBe('idle');
      expect(screen.getByTestId('error').textContent).toBe('Real-time SSE connection interrupted.');
    });
  });
  
  it('disables button while streaming', async () => {
    const handleStateChange = jest.fn();
    render(<TestComponent onStateChange={handleStateChange} />);
    
    const startButton = screen.getByTestId('start-audit');
    expect(startButton).not.toBeDisabled();
    
    fireEvent.click(startButton);
    
    await waitFor(() => {
      expect(startButton).toBeDisabled();
    });
  });
});