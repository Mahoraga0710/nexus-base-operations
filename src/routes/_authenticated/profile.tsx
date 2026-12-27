import { useEffect, useState } from "react";
import { createFileRoute } from "@tanstack/react-router";
import { useQueryClient } from "@tanstack/react-query";
import { ShieldCheck, ShieldOff } from "lucide-react";
import { toast } from "sonner";

import { AppShell } from "@/components/app-shell";
import { useAuth } from "@/components/auth-provider";
import { supabase } from "@/integrations/supabase/client";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";

export const Route = createFileRoute("/_authenticated/profile")({
  head: () => ({
    meta: [
      { title: "My profile | NEXUS Operations" },
      { name: "description", content: "Update your name, job title and contact details in NEXUS." },
      { property: "og:title", content: "My profile | NEXUS Operations" },
      { property: "og:description", content: "Update your name, job title and contact details in NEXUS." },
      { property: "og:type", content: "website" },
      { name: "twitter:card", content: "summary_large_image" },
    ],
  }),
  component: ProfilePage,
});

function ProfilePage() {
  const { profile, user, primaryRole } = useAuth();
  const queryClient = useQueryClient();
  const [fullName, setFullName] = useState("");
  const [jobTitle, setJobTitle] = useState("");
  const [phone, setPhone] = useState("");
  const [saving, setSaving] = useState(false);

  // 2FA / TOTP state
  const [totpFactorId, setTotpFactorId] = useState<string | null>(null);
  const [mfaLoading, setMfaLoading] = useState(false);
  const [enrollQr, setEnrollQr] = useState<string | null>(null);
  const [enrollSecret, setEnrollSecret] = useState<string | null>(null);
  const [enrollFactorId, setEnrollFactorId] = useState<string | null>(null);
  const [verifyCode, setVerifyCode] = useState("");

  useEffect(() => {
    setFullName(profile?.full_name ?? "");
    setJobTitle(profile?.job_title ?? "");
    setPhone(profile?.phone ?? "");
  }, [profile]);

  async function refreshMfaStatus() {
    const { data, error } = await supabase.auth.mfa.listFactors();
    if (error) return;
    const verified = data.totp.find((f) => f.status === "verified");
    setTotpFactorId(verified?.id ?? null);
  }

  useEffect(() => {
    if (user) refreshMfaStatus();
  }, [user]);

  async function handleSave(event: React.FormEvent) {
    event.preventDefault();
    if (!user) return;
    setSaving(true);
    const { error } = await supabase
      .from("profiles")
      .update({ full_name: fullName || null, job_title: jobTitle || null, phone: phone || null })
      .eq("id", user.id);
    setSaving(false);
    if (error) {
      toast.error(error.message);
      return;
    }
    toast.success("Profile saved");
    queryClient.invalidateQueries({ queryKey: ["account", user.id] });
  }

  async function startEnroll2FA() {
    setMfaLoading(true);
    const { data, error } = await supabase.auth.mfa.enroll({
      factorType: "totp",
      friendlyName: "NEXUS Authenticator",
    });
    setMfaLoading(false);
    if (error) {
      toast.error(error.message);
      return;
    }
    setEnrollFactorId(data.id);
    setEnrollQr(data.totp.qr_code);
    setEnrollSecret(data.totp.secret);
    setVerifyCode("");
  }

  async function confirmEnroll2FA(event: React.FormEvent) {
    event.preventDefault();
    if (!enrollFactorId) return;
    setMfaLoading(true);
    const { error } = await supabase.auth.mfa.challengeAndVerify({
      factorId: enrollFactorId,
      code: verifyCode.trim(),
    });
    setMfaLoading(false);
    if (error) {
      toast.error("Invalid verification code. Please try again.");
      return;
    }
    toast.success("Two-factor authentication enabled.");
    setEnrollQr(null);
    setEnrollSecret(null);
    setEnrollFactorId(null);
    setVerifyCode("");
    refreshMfaStatus();
  }

  async function disable2FA() {
    if (!totpFactorId) return;
    const confirmed = window.confirm("Disable two-factor authentication on your account?");
    if (!confirmed) return;
    setMfaLoading(true);
    const { error } = await supabase.auth.mfa.unenroll({ factorId: totpFactorId });
    setMfaLoading(false);
    if (error) {
      toast.error(error.message);
      return;
    }
    toast.success("Two-factor authentication disabled.");
    setTotpFactorId(null);
  }

  return (
    <AppShell title="My profile">
      <div className="space-y-6">
        <Card className="max-w-xl">
          <CardHeader>
            <CardTitle className="text-base">Account details</CardTitle>
          </CardHeader>
          <CardContent>
            <form onSubmit={handleSave} className="space-y-4">
              <div className="space-y-2">
                <Label htmlFor="email">Email</Label>
                <Input id="email" value={user?.email ?? ""} disabled />
              </div>
              <div className="space-y-2">
                <Label htmlFor="role">Role</Label>
                <Input id="role" value={primaryRole ?? "—"} disabled className="capitalize" />
              </div>
              <div className="space-y-2">
                <Label htmlFor="full_name">Full name</Label>
                <Input id="full_name" value={fullName} onChange={(e) => setFullName(e.target.value)} />
              </div>
              <div className="space-y-2">
                <Label htmlFor="job_title">Job title</Label>
                <Input id="job_title" value={jobTitle} onChange={(e) => setJobTitle(e.target.value)} />
              </div>
              <div className="space-y-2">
                <Label htmlFor="phone">Phone</Label>
                <Input id="phone" value={phone} onChange={(e) => setPhone(e.target.value)} />
              </div>
              <Button type="submit" disabled={saving}>
                {saving ? "Saving…" : "Save changes"}
              </Button>
            </form>
          </CardContent>
        </Card>

        <Card className="max-w-xl">
          <CardHeader>
            <div className="flex items-center justify-between gap-2">
              <div>
                <CardTitle className="text-base">Two-factor authentication (2FA)</CardTitle>
                <CardDescription>
                  Protect your account with an authenticator app (Google Authenticator, Authy, 1Password).
                </CardDescription>
              </div>
              {totpFactorId ? (
                <Badge className="gap-1">
                  <ShieldCheck className="size-3.5" /> Enabled
                </Badge>
              ) : (
                <Badge variant="outline" className="gap-1">
                  <ShieldOff className="size-3.5" /> Off
                </Badge>
              )}
            </div>
          </CardHeader>
          <CardContent className="space-y-4">
            {totpFactorId ? (
              <Button variant="outline" onClick={disable2FA} disabled={mfaLoading}>
                {mfaLoading ? "Updating…" : "Disable 2FA"}
              </Button>
            ) : enrollQr ? (
              <form onSubmit={confirmEnroll2FA} className="space-y-4">
                <p className="text-sm text-muted-foreground">
                  Scan this QR code with your authenticator app, then enter the 6-digit code below.
                </p>
                <div className="inline-block rounded-md border bg-white p-3">
                  <img src={enrollQr} alt="2FA QR code" className="size-44" />
                </div>
                {enrollSecret && (
                  <p className="text-xs text-muted-foreground">
                    Manual setup key: <code className="rounded bg-muted px-1.5 py-0.5">{enrollSecret}</code>
                  </p>
                )}
                <div className="max-w-xs space-y-2">
                  <Label htmlFor="mfa-code">6-digit code</Label>
                  <Input
                    id="mfa-code"
                    inputMode="numeric"
                    maxLength={6}
                    placeholder="123456"
                    value={verifyCode}
                    onChange={(e) => setVerifyCode(e.target.value)}
                    required
                  />
                </div>
                <div className="flex gap-2">
                  <Button type="submit" disabled={mfaLoading}>
                    {mfaLoading ? "Verifying…" : "Verify & enable"}
                  </Button>
                  <Button
                    type="button"
                    variant="outline"
                    onClick={() => {
                      setEnrollQr(null);
                      setEnrollSecret(null);
                      setEnrollFactorId(null);
                    }}
                  >
                    Cancel
                  </Button>
                </div>
              </form>
            ) : (
              <Button onClick={startEnroll2FA} disabled={mfaLoading}>
                {mfaLoading ? "Setting up…" : "Enable 2FA"}
              </Button>
            )}
          </CardContent>
        </Card>
      </div>
    </AppShell>
  );
}
