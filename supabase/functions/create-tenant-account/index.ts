import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) {
      return json({ error: "Missing Authorization" }, 401);
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;

    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
    });
    const admin = createClient(supabaseUrl, serviceKey);

    const token = authHeader.replace("Bearer ", "");
    const { data: userData, error: userErr } = await admin.auth.getUser(token);
    if (userErr || !userData.user) {
      return json({ error: "Invalid session" }, 401);
    }
    const callerId = userData.user.id;

    const body = await req.json();
    const propertyId = body.property_id as string | undefined;
    const unitId = body.unit_id as string | undefined;
    const fullName = String(body.full_name ?? "").trim();
    const phone = String(body.phone ?? "").trim();
    const email = String(body.email ?? "").trim().toLowerCase();

    if (!propertyId || !unitId || !fullName || !phone || !email) {
      return json({ error: "Missing required fields" }, 400);
    }

    const { data: property } = await admin
      .from("properties")
      .select("id, owner_id")
      .eq("id", propertyId)
      .maybeSingle();

    let allowed = property?.owner_id === callerId;
    if (!allowed) {
      const { data: member } = await admin
        .from("property_members")
        .select("id")
        .eq("property_id", propertyId)
        .eq("user_id", callerId)
        .maybeSingle();
      allowed = !!member;
    }
    if (!allowed) return json({ error: "Forbidden" }, 403);

    const { data: unit } = await admin
      .from("units")
      .select("id, status, property_id, unit_types(rent_kes)")
      .eq("id", unitId)
      .maybeSingle();

    if (!unit || unit.property_id !== propertyId) {
      return json({ error: "Unit not found" }, 404);
    }
    if (unit.status !== "vacant") {
      return json({ error: "Unit is not vacant" }, 400);
    }

    const nationalId = String(body.national_id ?? "").trim();

    const { data: existingTenants } = await admin
      .from("tenants")
      .select("phone, national_id")
      .eq("property_id", propertyId);

    if (
      (existingTenants ?? []).some(
        (t: { phone?: string }) =>
          String(t.phone ?? "").trim().toLowerCase() === phone.toLowerCase(),
      )
    ) {
      return json({ error: "That phone number is already registered" }, 409);
    }
    if (
      nationalId &&
      (existingTenants ?? []).some(
        (t: { national_id?: string | null }) =>
          String(t.national_id ?? "").trim().toLowerCase() ===
          nationalId.toLowerCase(),
      )
    ) {
      return json({ error: "That national ID is already registered" }, 409);
    }

    const password = phone.replace(/[^0-9]/g, "");
    if (password.length < 6) {
      return json({
        error: "Phone must yield at least 6 digits for initial password",
      }, 400);
    }

    const rentRaw = (unit.unit_types as { rent_kes?: number } | null)?.rent_kes;
    const rent = Number(rentRaw ?? 0);

    const { data: created, error: createErr } = await admin.auth.admin.createUser({
      email,
      password,
      email_confirm: true,
      user_metadata: { full_name: fullName, role: "tenant", phone },
    });
    if (createErr || !created.user) {
      return json({ error: createErr?.message ?? "Auth create failed" }, 500);
    }
    const newUserId = created.user.id;

    await admin.from("profiles").upsert({
      id: newUserId,
      full_name: fullName,
      phone,
      role: "tenant",
    });

    // Avoid duplicate profile from auth trigger with wrong role
    await admin.from("profiles").update({ role: "tenant", phone, full_name: fullName })
      .eq("id", newUserId);

    const { data: tenant, error: tenantErr } = await admin
      .from("tenants")
      .insert({
        property_id: propertyId,
        user_id: newUserId,
        full_name: fullName,
        phone,
        email,
        alt_phone: body.alt_phone ?? null,
        national_id: nationalId || null,
        next_of_kin_name: body.next_of_kin_name ?? null,
        next_of_kin_phone: body.next_of_kin_phone ?? null,
      })
      .select()
      .single();
    if (tenantErr || !tenant) {
      return json({ error: tenantErr?.message ?? "Tenant insert failed" }, 500);
    }

    const { error: tenancyErr } = await admin.from("tenancies").insert({
      unit_id: unitId,
      tenant_id: tenant.id,
      start_date: new Date().toISOString().slice(0, 10),
      rent_kes_snapshot: rent,
      deposit_kes: body.deposit_kes ?? null,
      deposit_paid: body.deposit_paid ?? false,
      is_active: true,
    });
    if (tenancyErr) {
      return json({ error: tenancyErr.message }, 500);
    }

    await admin.from("notifications").insert({
      user_id: callerId,
      property_id: propertyId,
      type: "tenancy_created",
      title: "Tenant registered",
      body:
        `${fullName} assigned — login ${email} (initial password = phone digits)`,
    });

    // silence unused
    void userClient;

    return json({ ok: true, tenant_id: tenant.id, user_id: newUserId });
  } catch (e) {
    return json({ error: String(e) }, 500);
  }
});

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}
