import type { Metadata, Viewport } from 'next';
import { Inter } from 'next/font/google';
import './globals.css';

const inter = Inter({ 
  subsets: ['latin'],
  display: 'swap',
  variable: '--font-inter',
});

export const metadata: Metadata = {
  title: 'DocuFlow AI - Autonomous Document Audit & RAG Platform',
  description: 'Hybrid RAG · LangGraph Agent · Real-Time SSE · LLMOps Quality Gate',
  keywords: ['RAG', 'LangGraph', 'AI Audit', 'Document Analysis', 'LLMOps'],
  authors: [{ name: 'DocuFlow AI Team' }],
  openGraph: {
    title: 'DocuFlow AI',
    description: 'Autonomous Document Audit & RAG Platform',
    type: 'website',
  },
};

export const viewport: Viewport = {
  themeColor: '#020617',
  width: 'device-width',
  initialScale: 1,
};

export default function RootLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return (
    <html lang="fr" className={`${inter.variable} antialiased`}>
      <head>
        <link rel="preconnect" href="https://fonts.googleapis.com" />
        <link rel="preconnect" href="https://fonts.gstatic.com" crossOrigin="anonymous" />
      </head>
      <body className="font-sans bg-slate-950 text-slate-100 min-h-screen">
        {children}
      </body>
    </html>
  );
}