import type { Metadata } from 'next';
import './globals.css';

export const metadata: Metadata = {
  title: 'DocuFlow AI — Intelligent Document Audit Platform',
  description: 'Hybrid RAG, LangGraph Agents and LLMOps Observability',
};

/**
 * Layout racine de l'application Next.js.
 */
export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html lang="fr">
      <body>{children}</body>
    </html>
  );
}
