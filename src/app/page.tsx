import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";

// דף בית זמני. בשלבים הבאים יוחלף בהפניה לדשבורד או לדף הפרופיל הציבורי.
export default function Home() {
  return (
    <main className="flex flex-1 items-center justify-center bg-muted/40 p-6">
      <Card className="w-full max-w-md">
        <CardHeader>
          <CardTitle className="text-2xl">מערכת קביעת פגישות</CardTitle>
        </CardHeader>
        <CardContent className="space-y-2 text-muted-foreground">
          <p>הפרויקט הוקם בהצלחה (שלב 0).</p>
          <p>
            אזור זמן ברירת מחדל: <span dir="ltr">Asia/Jerusalem</span>
          </p>
        </CardContent>
      </Card>
    </main>
  );
}
