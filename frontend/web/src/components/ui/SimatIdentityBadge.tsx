import { BadgeCheck, FlaskConical, ShieldCheck } from "lucide-react";
import type { SimatMode } from "../../types";
import { Badge } from "./Badge";

type SimatBadgeSize = "xs" | "sm" | "md";

/**
 * Label identitas SIMAT. Sebutan "Terverifikasi SIMAT UNIRA" hanya dipakai bila
 * backend benar-benar berjalan pada mode http resmi. Mode mock selalu ditandai
 * sebagai simulasi agar tidak menyesatkan pengguna.
 */
export function SimatIdentityBadge({
  mode,
  size = "sm",
  className,
}: {
  mode?: SimatMode | null;
  size?: SimatBadgeSize;
  className?: string;
}) {
  if (mode === "mock") {
    return (
      <Badge
        tone="amber"
        size={size}
        className={className}
        title="Data identitas berasal dari klien mock untuk pengujian, bukan SIMAT resmi."
      >
        <FlaskConical className="size-3" />
        Mode Simulasi
      </Badge>
    );
  }

  if (mode === "http") {
    return (
      <Badge
        tone="gold"
        size={size}
        className={className}
        title="Identitas diverifikasi melalui autentikasi resmi SIMAT UNIRA."
      >
        <BadgeCheck className="size-3" />
        Terverifikasi SIMAT UNIRA
      </Badge>
    );
  }

  return (
    <Badge
      tone="slate"
      size={size}
      className={className}
      title="Sesi memakai identitas SIMAT, tetapi mode koneksi belum dapat dipastikan."
    >
      <ShieldCheck className="size-3" />
      Identitas SIMAT
    </Badge>
  );
}

export function simatBadgeMode(
  user:
    | {
        authProvider?: string;
        simatMode?: SimatMode;
        simatVerified?: boolean;
      }
    | null
    | undefined,
  configMode?: SimatMode | null,
): SimatMode | null {
  if (!user || user.authProvider !== "simat") return null;
  // Status verifikasi wajib berasal dari backend untuk sesi aktif. Mode
  // konfigurasi saja tidak cukup untuk menampilkan label "Terverifikasi".
  if (user.simatVerified !== true) return null;
  return user.simatMode ?? configMode ?? null;
}
