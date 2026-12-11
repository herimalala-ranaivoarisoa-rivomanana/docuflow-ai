import React from 'react';
import { render, screen, fireEvent } from '@testing-library/react';
import { AuditResultsPanel } from '@/components/AuditResultsPanel';
import type { RetrievedChunk, StructuredAuditData } from '@/hooks/useAgentStream';

const mockStructuredData: StructuredAuditData = {
  total_amount: 1500.00,
  currency: 'EUR',
  anomalies_detected: ['Unusual payment terms', 'Missing tax ID'],
  requires_human_review: true,
};

const mockChunks: RetrievedChunk[] = [
  {
    chunk_id: 'chunk-1',
    content: 'Invoice total: 1500 EUR with payment terms of 30 days',
    page_number: 1,
    similarity: 0.95,
  },
  {
    chunk_id: 'chunk-2',
    content: 'Late payment penalty: 2% per month after due date',
    page_number: 2,
    similarity: 0.87,
  },
];

describe('AuditResultsPanel', () => {
  it('renders structured data JSON', () => {
    render(
      <AuditResultsPanel
        structuredData={mockStructuredData}
        summary="Test audit summary"
        latencySeconds={2.5}
        chunks={mockChunks}
      />
    );
    
    expect(screen.getByText('JSON Output')).toBeInTheDocument();
    expect(screen.getByText('1500')).toBeInTheDocument();
    expect(screen.getByText('EUR')).toBeInTheDocument();
    expect(screen.getByText('Unusual payment terms')).toBeInTheDocument();
    expect(screen.getByText('Missing tax ID')).toBeInTheDocument();
  });
  
  it('shows n8n webhook trigger warning when requires_human_review is true', () => {
    render(
      <AuditResultsPanel
        structuredData={mockStructuredData}
        summary="Test audit summary"
        latencySeconds={2.5}
        chunks={mockChunks}
      />
    );
    
    expect(screen.getByText('n8n Webhook Triggered')).toBeInTheDocument();
    expect(screen.getByTestId('alert-triangle')).toBeInTheDocument();
  });
  
  it('does not show webhook warning when requires_human_review is false', () => {
    const dataWithoutReview = {
      ...mockStructuredData,
      requires_human_review: false,
    };
    
    render(
      <AuditResultsPanel
        structuredData={dataWithoutReview}
        summary="Test audit summary"
        latencySeconds={2.5}
        chunks={mockChunks}
      />
    );
    
    expect(screen.queryByText('n8n Webhook Triggered')).not.toBeInTheDocument();
  });
  
  it('renders audit report summary', () => {
    render(
      <AuditResultsPanel
        structuredData={mockStructuredData}
        summary="This is a test audit summary with multiple lines.\nSecond line here."
        latencySeconds={2.5}
        chunks={mockChunks}
      />
    );
    
    expect(screen.getByText('Audit Report')).toBeInTheDocument();
    expect(screen.getByText('This is a test audit summary')).toBeInTheDocument();
    expect(screen.getByText('Second line here.')).toBeInTheDocument();
    expect(screen.getByText('2.5s')).toBeInTheDocument();
  });
  
  it('renders RAG sources with page numbers and similarity scores', () => {
    render(
      <AuditResultsPanel
        structuredData={mockStructuredData}
        summary="Test audit summary"
        latencySeconds={2.5}
        chunks={mockChunks}
      />
    );
    
    expect(screen.getByText('RAG Sources (2)')).toBeInTheDocument();
    expect(screen.getByText('Page 1')).toBeInTheDocument();
    expect(screen.getByText('Page 2')).toBeInTheDocument();
    expect(screen.getByText('95.0%')).toBeInTheDocument();
    expect(screen.getByText('87.0%')).toBeInTheDocument();
    expect(screen.getByText('Invoice total: 1500 EUR')).toBeInTheDocument();
    expect(screen.getByText('Late payment penalty')).toBeInTheDocument();
  });
  
  it('handles null structuredData gracefully', () => {
    render(
      <AuditResultsPanel
        structuredData={null}
        summary=""
        latencySeconds={null}
        chunks={mockChunks}
      />
    );
    
    expect(screen.queryByText('JSON Output')).not.toBeInTheDocument();
    expect(screen.queryByText('Audit Report')).not.toBeInTheDocument();
    expect(screen.getByText('RAG Sources (2)')).toBeInTheDocument();
  });
  
  it('handles empty chunks array', () => {
    render(
      <AuditResultsPanel
        structuredData={mockStructuredData}
        summary="Test audit summary"
        latencySeconds={2.5}
        chunks={[]}
      />
    );
    
    expect(screen.queryByText('RAG Sources')).not.toBeInTheDocument();
    expect(screen.getByText('JSON Output')).toBeInTheDocument();
    expect(screen.getByText('Audit Report')).toBeInTheDocument();
  });
});