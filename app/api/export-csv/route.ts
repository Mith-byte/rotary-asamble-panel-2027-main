import { createClient } from "@/lib/supabase/server";
import { createAdminClient } from "@/lib/supabase/admin";
import { dutyLabelWithTerm } from "@/lib/duties";
import { NextResponse } from "next/server";
import { isAdminEmail } from "@/lib/admin";

type PaymentRow = {
  id: string;
  user_id: string;
  amount: number;
  currency: string;
  status: string;
  pos_transaction_id: string | null;
  merchant_order_id: string | null;
  updated_at: string;
};

function paymentDate(value: string): string {
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return "";
  return new Intl.DateTimeFormat("tr-TR", {
    timeZone: "Europe/Istanbul",
    dateStyle: "short",
    timeStyle: "short",
  }).format(date);
}

function paidAmount(payments: PaymentRow[]): string {
  const totals = new Map<string, number>();
  for (const payment of payments) {
    const currency = payment.currency || "TRY";
    totals.set(currency, (totals.get(currency) ?? 0) + Number(payment.amount));
  }
  return Array.from(totals, ([currency, amount]) => `${amount.toFixed(2)} ${currency}`).join("; ");
}

export async function GET() {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();

  if (!user) {
    return NextResponse.json({ error: "Unauthorized" }, { status: 401 });
  }

  const admin = createAdminClient();

  // Verify admin role
  const isAdmin = isAdminEmail(user.email);
  const { data: profile } = await admin
    .from("profiles")
    .select("role")
    .eq("id", user.id)
    .maybeSingle();

  if (profile?.role !== "admin" && !isAdmin) {
    return NextResponse.json({ error: "Forbidden" }, { status: 403 });
  }

  // Fetch all users with package names
  const { data: users, error } = await admin
    .from("profiles")
    .select("*, packages!package_id(name, early_bird_price, round_1_price, round_2_price)");

  if (error) {
    return NextResponse.json({ error: error.message }, { status: 500 });
  }

  // Read every page so payment totals are not limited to the first API page.
  const paymentsByUser = new Map<string, PaymentRow[]>();
  let paymentOffset = 0;
  while (true) {
    const { data: paymentPage, error: paymentError } = await admin
      .from("payment_transactions")
      .select("id, user_id, amount, currency, status, pos_transaction_id, merchant_order_id, updated_at")
      .order("id", { ascending: true })
      .range(paymentOffset, paymentOffset + 999);
    if (paymentError) {
      return NextResponse.json({ error: paymentError.message }, { status: 500 });
    }
    if (!paymentPage?.length) break;
    for (const payment of paymentPage as PaymentRow[]) {
      if (!["completed", "paid", "success"].includes(payment.status)) continue;
      const list = paymentsByUser.get(payment.user_id) ?? [];
      list.push(payment);
      paymentsByUser.set(payment.user_id, list);
    }
    paymentOffset += paymentPage.length;
  }

  // Sort: accepted first, then by first_name + last_name
  const sorted = (users ?? []).sort((a, b) => {
    if (a.status === "accepted" && b.status !== "accepted") return -1;
    if (a.status !== "accepted" && b.status === "accepted") return 1;
    const nameA = `${a.first_name ?? ""} ${a.last_name ?? ""}`.toLowerCase();
    const nameB = `${b.first_name ?? ""} ${b.last_name ?? ""}`.toLowerCase();
    return nameA.localeCompare(nameB, "tr");
  });

  // Build CSV
  const headers = [
    "Ad",
    "Soyad",
    "TC Kimlik No",
    "Doğum Tarihi",
    "E-posta",
    "Telefon",
    "Kulüp",
    "Görev",
    "Cinsiyet",
    "Bağışçı Türü",
    "Paket",
    "Oda Kayıt Tipi",
    "Oda Tercihi 1",
    "Oda Tercihi 2",
    "Kayıt Dönemi",
    "Durum",
    "Ödenen Tutar",
    "Ödeme Yöntemi",
    "Ödeme Tarihi",
    "İşlem Referansı",
  ];

  const escapeField = (val: string) => {
    let clean = val;
    // CSV Formula Injection Savunması: Hücre =, +, -, @, tab veya satırbaşı ile başlıyorsa tek tırnakla kaçış yap
    if (/^[=+\-@\t\r]/.test(clean)) {
      clean = `'${clean}`;
    }
    if (clean.includes(",") || clean.includes('"') || clean.includes("\n")) {
      return `"${clean.replace(/"/g, '""')}"`;
    }
    return clean;
  };

  const pricingLabels: Record<string, string> = {
    early_bird: "Erken Kayıt",
    round_1: "1. Dalga",
    round_2: "2. Dalga",
  };

  const rows = sorted.map((u) => {
    const pkg = u.packages as unknown as {
      name: string;
      early_bird_price: number | null;
      round_1_price: number | null;
      round_2_price: number | null;
    } | null;
    const raw = u as Record<string, unknown>;
    const tc = raw.tc_kimlik as string | undefined;
    const birth = raw.birth_date as string | undefined;
    const donorTypesArr = (raw.donor_types as string[] | undefined) ?? [];
    const donorTypesStr = Array.isArray(donorTypesArr) ? donorTypesArr.join(", ") : "";
    const regType = raw.room_registration_type === "room" ? "Oda Kaydı (Tüm Oda)" : "Bireysel Kayıt";
    const pref1 = (raw.roommate_preference_1 as string | undefined) ?? "";
    const pref2 = (raw.roommate_preference_2 as string | undefined) ?? "";
    const payments = (paymentsByUser.get(u.id) ?? []).sort((a, b) =>
      a.updated_at.localeCompare(b.updated_at)
    );
    const manual = u.status === "accepted" && payments.length === 0;
    const periodPrice = pkg && u.pricing_type && ["early_bird", "round_1", "round_2"].includes(u.pricing_type)
      ? pkg[`${u.pricing_type}_price` as "early_bird_price" | "round_1_price" | "round_2_price"]
      : null;
    const manualAmount = u.total_amount ?? periodPrice;
    const amount = payments.length
      ? paidAmount(payments)
      : manual
        ? manualAmount == null ? "" : `${Number(manualAmount).toFixed(2)} TRY`
        : "0";
    const method = payments.length ? "Sanal POS" : manual ? "Manuel Onay" : "";
    const dates = payments.map((payment) => paymentDate(payment.updated_at)).filter(Boolean).join("; ");
    const references = payments
      .map((payment) => payment.pos_transaction_id || payment.merchant_order_id || "")
      .filter(Boolean)
      .join("; ");

    return [
      u.first_name ?? "",
      u.last_name ?? "",
      tc ? `'${tc}` : "",
      birth ?? "",
      u.email ?? "",
      u.phone ? `+${u.phone}` : "",
      u.club ?? "",
      dutyLabelWithTerm(u.gorev) ?? "",
      u.gender ?? "",
      donorTypesStr,
      pkg?.name ?? "",
      regType,
      pref1,
      pref2,
      pricingLabels[u.pricing_type as string] ?? (u.pricing_type ?? ""),
      u.status === "accepted" ? "Onaylı" : "Beklemede",
      amount,
      method,
      dates,
      references,
    ].map(escapeField).join(",");
  });

  const bom = "\uFEFF";
  const csv = bom + [headers.join(","), ...rows].join("\n");

  return new Response(csv, {
    headers: {
      "Content-Type": "text/csv; charset=utf-8",
      "Content-Disposition": `attachment; filename="kullanicilar-${new Date().toISOString().slice(0, 10)}.csv"`,
    },
  });
}
