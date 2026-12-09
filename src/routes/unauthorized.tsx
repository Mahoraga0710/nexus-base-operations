import { createFileRoute, Link } from "@tanstack/react-router";

import { Button } from "@/components/ui/button";

export const Route = createFileRoute("/unauthorized")({
  head: () => ({
    meta: [
      { title: "Access pending | NEXUS" },
      { name: "description", content: "This NEXUS workspace is available to approved company staff." },
      { property: "og:title", content: "Access pending | NEXUS" },
      { property: "og:description", content: "This NEXUS workspace is available to approved company staff." },
      { property: "og:type", content: "website" },
      { name: "twitter:card", content: "summary_large_image" },
    ],
  }),
  component: UnauthorizedPage,
});

function UnauthorizedPage() {
  return (
    <main className="flex min-h-screen items-center justify-center bg-background px-6">
      <section className="max-w-md text-center">
        <p className="mb-2 text-sm font-medium text-muted-foreground">NEXUS WORKSPACE</p>
        <h1 className="font-display text-2xl font-semibold">Access is limited to approved staff</h1>
        <p className="mt-3 text-sm text-muted-foreground">
          Ask a workspace admin to approve your account. Once approved, sign in again to continue.
        </p>
        <Button asChild className="mt-6">
          <Link to="/auth">Go to sign in</Link>
        </Button>
      </section>
    </main>
  );
}