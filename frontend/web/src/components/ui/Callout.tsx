import type { ReactNode } from "react";
import {
  CircleAlert,
  CircleCheckBig,
  Info,
  TriangleAlert,
  type LucideIcon,
} from "lucide-react";
import { cn } from "../../lib/cn";

export type CalloutVariant = "info" | "warning" | "danger" | "success";

const VARIANT_STYLES: Record<
  CalloutVariant,
  {
    container: string;
    icon: string;
    Icon: LucideIcon;
  }
> = {
  /*
   * Palet amber/rose proyek ini sengaja dibalik untuk tema gelap: shade
   * 50-300 gelap dan 400-900 terang. Teks karena itu memakai shade 800
   * (krem) supaya kontras tetap di atas 4,5:1; shade 100 justru gelap.
   */
  warning: {
    container: "border-amber-400/30 bg-amber-500/10 text-amber-800",
    icon: "text-amber-300",
    Icon: TriangleAlert,
  },
  danger: {
    container: "border-rose-400/30 bg-rose-500/10 text-rose-800",
    icon: "text-rose-300",
    Icon: CircleAlert,
  },
  success: {
    container: "border-emerald-400/30 bg-emerald-500/10 text-emerald-100",
    icon: "text-emerald-300",
    Icon: CircleCheckBig,
  },
  info: {
    container: "border-cyan-400/30 bg-cyan-500/10 text-cyan-100",
    icon: "text-cyan-300",
    Icon: Info,
  },
};

/**
 * Kotak catatan/alert bersama. Semua teks memakai ukuran minimum 14 px dan
 * warna terang di atas latar transparan gelap agar tetap terbaca, termasuk
 * ketika berada di atas glow atau gradien.
 */
export function Callout({
  variant = "info",
  title,
  children,
  icon,
  action,
  className,
  role,
}: {
  variant?: CalloutVariant;
  title?: ReactNode;
  children: ReactNode;
  icon?: LucideIcon;
  action?: ReactNode;
  className?: string;
  role?: "alert" | "status";
}) {
  const config = VARIANT_STYLES[variant];
  const Icon = icon ?? config.Icon;

  return (
    <div
      role={role}
      className={cn(
        "flex flex-wrap items-start gap-3 rounded-xl border px-4 py-3 text-sm leading-relaxed",
        config.container,
        className,
      )}
    >
      <Icon
        className={cn("mt-0.5 size-4 shrink-0", config.icon)}
        aria-hidden="true"
      />
      <div className="min-w-0 flex-1">
        {title ? <p className="text-sm font-semibold">{title}</p> : null}
        <div className={cn("text-sm leading-relaxed", title && "mt-1")}>
          {children}
        </div>
      </div>
      {action ? (
        <div className="ml-auto flex shrink-0 flex-wrap items-center gap-2">
          {action}
        </div>
      ) : null}
    </div>
  );
}
