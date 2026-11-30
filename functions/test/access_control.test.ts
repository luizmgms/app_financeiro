import { test } from "node:test";
import * as assert from "node:assert/strict";
import {
  AllowedEmailRole,
  AllowedEmailSnapshot,
  AllowedEmailStore,
  assertCallerApproved,
  evaluateBlockingAccess,
  handleManageAllowedEmailRequest,
  isEmailAllowedInStore,
  normalizeEmail,
} from "../src/access_control";

class InMemoryAllowedEmailStore implements AllowedEmailStore {
  readonly docs = new Map<string, Record<string, unknown>>();

  seed(email: string, data: Record<string, unknown>) {
    this.docs.set(normalizeEmail(email), data);
  }

  async getAllowedEmail(email: string): Promise<AllowedEmailSnapshot> {
    const key = normalizeEmail(email);
    const entry = this.docs.get(key);
    return {
      exists: Boolean(entry),
      data: () => entry,
    };
  }

  async upsertAllowedEmail(params: {
    email: string;
    role: AllowedEmailRole;
    enabled: boolean;
    notes: string | null;
    actorUid: string;
  }): Promise<void> {
    this.docs.set(params.email, {
      email: params.email,
      role: params.role,
      enabled: params.enabled,
      notes: params.notes,
      createdByUid: params.actorUid,
    });
  }

  async deleteAllowedEmail(email: string): Promise<void> {
    this.docs.delete(normalizeEmail(email));
  }
}

test("evaluateBlockingAccess permite e-mail pré-aprovado normalizando caixa/espaços", async () => {
  const store = new InMemoryAllowedEmailStore();
  store.seed("luiz.mg.ms@gmail.com", {
    email: "luiz.mg.ms@gmail.com",
    role: "admin",
    enabled: true,
  });

  const res = await evaluateBlockingAccess({
    store,
    email: "  Luiz.Mg.Ms@GMAIL.com ",
    mode: "create",
  });

  assert.equal(res.email, "luiz.mg.ms@gmail.com");
  assert.equal(res.role, "admin");
  assert.deepEqual(res.customClaims, { approved: true, role: "admin" });
});

test("evaluateBlockingAccess bloqueia e-mail ausente ou desabilitado no cadastro e no login", async () => {
  const store = new InMemoryAllowedEmailStore();
  store.seed("revogado@teste.com", {
    email: "revogado@teste.com",
    role: "user",
    enabled: false,
  });

  await assert.rejects(
    evaluateBlockingAccess({
      store,
      email: "intruso@teste.com",
      mode: "create",
    }),
    /não está pré-aprovado/,
  );

  await assert.rejects(
    evaluateBlockingAccess({
      store,
      email: "revogado@teste.com",
      mode: "signin",
    }),
    /desativado pelo administrador/,
  );

  await assert.rejects(
    evaluateBlockingAccess({
      store,
      email: "",
      mode: "create",
    }),
    /e-mail válido/,
  );
});

test("assertCallerApproved exige sessão autenticada, approved=true e email_verified=true", () => {
  assert.throws(() => assertCallerApproved(undefined), /não autenticado/);
  assert.throws(
    () =>
      assertCallerApproved({
        uid: "u1",
        token: { approved: true, email_verified: false },
      }),
    /e-mail verificado/,
  );
  assert.throws(
    () =>
      assertCallerApproved({
        uid: "u1",
        token: { approved: false, email_verified: true },
      }),
    /pré-aprovadas/,
  );
  assert.equal(
    assertCallerApproved({
      uid: "u1",
      token: { approved: true, email_verified: true },
    }),
    "u1",
  );
});

test("handleManageAllowedEmailRequest permite admin gerenciar allowlist e impede auto-bloqueio", async () => {
  const store = new InMemoryAllowedEmailStore();
  store.seed("luiz.mg.ms@gmail.com", {
    email: "luiz.mg.ms@gmail.com",
    role: "admin",
    enabled: true,
  });

  const claimSyncCalls: Array<{
    email: string;
    claims: { approved: boolean; role: AllowedEmailRole };
  }> = [];
  const syncAuthUserClaims = async (
    email: string,
    claims: { approved: boolean; role: AllowedEmailRole },
  ) => {
    claimSyncCalls.push({ email, claims });
  };

  const adminAuth = {
    uid: "admin_uid",
    token: {
      email: "luiz.mg.ms@gmail.com",
      approved: true,
      email_verified: true,
      role: "admin",
    },
  };

  const added = await handleManageAllowedEmailRequest({
    store,
    auth: adminAuth,
    requestData: {
      action: "upsert",
      email: "Convidado@Empresa.com",
      role: "user",
      enabled: true,
      notes: "Acesso autorizado",
    },
    syncAuthUserClaims,
  });

  assert.equal(added.email, "convidado@empresa.com");
  assert.equal(await isEmailAllowedInStore(store, "convidado@empresa.com"), true);
  assert.deepEqual(claimSyncCalls[0], {
    email: "convidado@empresa.com",
    claims: { approved: true, role: "user" },
  });

  await assert.rejects(
    handleManageAllowedEmailRequest({
      store,
      auth: adminAuth,
      requestData: {
        action: "upsert",
        email: "luiz.mg.ms@gmail.com",
        role: "user",
        enabled: false,
      },
      syncAuthUserClaims,
    }),
    /próprio acesso de administrador/,
  );

  await assert.rejects(
    handleManageAllowedEmailRequest({
      store,
      auth: {
        uid: "user_uid",
        token: {
          email: "convidado@empresa.com",
          approved: true,
          email_verified: true,
          role: "user",
        },
      },
      requestData: {
        action: "delete",
        email: "convidado@empresa.com",
      },
      syncAuthUserClaims,
    }),
    /Apenas administradores/,
  );

  const removed = await handleManageAllowedEmailRequest({
    store,
    auth: adminAuth,
    requestData: {
      action: "delete",
      email: "convidado@empresa.com",
    },
    syncAuthUserClaims,
  });

  assert.equal(removed.action, "delete");
  assert.equal(await isEmailAllowedInStore(store, "convidado@empresa.com"), false);
  assert.deepEqual(claimSyncCalls[1], {
    email: "convidado@empresa.com",
    claims: { approved: false, role: "user" },
  });
});
