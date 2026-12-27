import { createFileRoute, Link } from "@tanstack/react-router";
import { ArrowUpRight, Hexagon } from "lucide-react";

import { useAuth } from "@/components/auth-provider";
import { supabase } from "@/integrations/supabase/client";

export const Route = createFileRoute("/")({
  head: () => ({
    meta: [
      { title: "NEXUS" },
      { name: "description", content: "Clients, projects, tasks — one quiet place." },
      { property: "og:title", content: "NEXUS" },
      { property: "og:description", content: "Clients, projects, tasks — one quiet place." },
      { property: "og:type", content: "website" },
      { name: "twitter:card", content: "summary_large_image" },
    ],
  }),
  component: Landing,
});

function Landing() {
  const { session } = useAuth();

  return (
    <div
      className="relative flex min-h-screen flex-col overflow-hidden bg-[#f4f1ea] text-[#141413] dark:bg-[#141413] dark:text-[#f4f1ea]"
      style={{ fontFamily: '"Space Mono", ui-monospace, monospace' }}
    >
      {/* Subtle zine dot grid */}
      <div
        aria-hidden="true"
        className="pointer-events-none fixed inset-0 z-0 opacity-[0.16] dark:opacity-[0.1]"
        style={{
          backgroundImage: "radial-gradient(currentColor 1px, transparent 1px)",
          backgroundSize: "22px 22px",
        }}
      />

      {/* Hidden line-art Easter egg */}
      <img
        src="/art/showman.jpg"
        alt=""
        aria-hidden="true"
        className="pointer-events-none fixed bottom-0 right-4 z-0 h-[56vh] w-auto select-none object-contain opacity-[0.07] mix-blend-multiply dark:invert dark:opacity-[0.06] dark:mix-blend-screen"
      />

      <header className="relative z-10 mx-auto flex w-full max-w-5xl items-center justify-between px-6 py-7">
        <Link to="/" className="group flex items-center gap-2.5">
          <span className="flex size-9 items-center justify-center border-2 border-current bg-[#17727c] text-[#f4f1ea] shadow-[3px_3px_0_0_currentColor] transition-transform group-hover:-translate-x-0.5 group-hover:-translate-y-0.5">
            <Hexagon className="size-4" />
          </span>
          <span className="text-2xl font-extrabold tracking-tight" style={{ fontFamily: '"Syne", sans-serif' }}>
            NEXUS
          </span>
        </Link>

        <div className="flex items-center gap-3">
          {session && (
            <button
              type="button"
              onClick={() => supabase.auth.signOut()}
              className="text-xs font-bold uppercase tracking-wider opacity-60 underline-offset-4 hover:opacity-100 hover:underline"
            >
              Sign out
            </button>
          )}
          <Link
            to={session ? "/dashboard" : "/auth"}
            className="inline-flex items-center gap-1.5 border-2 border-current bg-[#f4f1ea] px-4 py-2 text-xs font-bold uppercase tracking-wider shadow-[3px_3px_0_0_currentColor] transition-all hover:translate-x-[2px] hover:translate-y-[2px] hover:shadow-[1px_1px_0_0_currentColor] dark:bg-[#1e1e1c]"
          >
            {session ? "Dashboard" : "Sign in"}
            <ArrowUpRight className="size-3.5" />
          </Link>
        </div>
      </header>

      <main className="relative z-10 mx-auto flex w-full max-w-5xl flex-1 flex-col justify-center px-6 pb-20">
        <h1
          className="max-w-3xl text-5xl font-extrabold leading-[1.0] tracking-tight sm:text-7xl"
          style={{ fontFamily: '"Syne", sans-serif' }}
        >
          Work, minus the noise.
        </h1>

        <p
          className="mt-6 max-w-md text-base opacity-80 sm:text-lg"
          style={{ fontFamily: '"Nunito", sans-serif' }}
        >
          Your clients projects and tasks in one place, that&apos;s the goal. Hopefully.
        </p>

        <div className="mt-10">
          <Link
            to={session ? "/dashboard" : "/auth"}
            className="inline-flex items-center gap-2 border-2 border-current bg-[#17727c] px-6 py-3.5 text-sm font-bold uppercase tracking-wider text-[#f4f1ea] shadow-[4px_4px_0_0_#141413] transition-all hover:translate-x-[2px] hover:translate-y-[2px] hover:shadow-[2px_2px_0_0_#141413] dark:shadow-[4px_4px_0_0_#f4f1ea]"
          >
            {session ? "Enter" : "Get started"}
            <ArrowUpRight className="size-4" />
          </Link>
        </div>
      </main>

      <p
        className="pointer-events-none fixed bottom-4 left-6 z-10 select-none text-xs opacity-25"
        style={{ fontFamily: '"Nunito", sans-serif' }}
      >
        one of many iterations, work in progress...
      </p>
    </div>
  );
}
