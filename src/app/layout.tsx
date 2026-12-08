import type { Metadata } from "next";
import { Heebo, Geist_Mono } from "next/font/google";
import { DirectionProvider } from "@base-ui/react/direction-provider";
import "./globals.css";

// גופן עברי ראשי
const heebo = Heebo({
  variable: "--font-sans",
  subsets: ["hebrew", "latin"],
});

const geistMono = Geist_Mono({
  variable: "--font-geist-mono",
  subsets: ["latin"],
});

export const metadata: Metadata = {
  title: "קביעת פגישה",
  description: "מערכת לקביעת פגישות",
};

export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html
      lang="he"
      dir="rtl"
      className={`${heebo.variable} ${geistMono.variable} h-full antialiased`}
    >
      <body className="min-h-full flex flex-col">
        <DirectionProvider direction="rtl">{children}</DirectionProvider>
      </body>
    </html>
  );
}
