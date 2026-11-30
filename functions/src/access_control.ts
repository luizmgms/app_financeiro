import * as admin from "firebase-admin";
import { HttpsError } from "firebase-functions/v2/https";

export const ALLOWED_EMAILS_COLLECTION = "allowed_emails";

export type AllowedEmailRole = "admin" | "user";

export interface InitialAllowedEmailSeed {
  email: string;
  role: AllowedEmailRole;
  notes: string;
}

export const INITIAL_ALLOWED_EMAILS: readonly InitialAllowedEmailSeed[] = [
  {
    email: "luiz.mg.ms@gmail.com",
    role: "admin",
    notes: "Administrador principal",
  },
  {
    email: "luiz.mg@hotmail.com",
    role: "user",
    notes: "Pré-aprovado inicialmente",
  },
  {
    email: "luiz.sousa@tre-pi.jus.br",
    role: "user",
    notes: "Pré-aprovado inicialmente",
  },
];

const EMAIL_PATTERN = /^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$/;

export function normalizeEmail(raw: unknown): string {
  return typeof raw === "string" ? raw.trim().toLowerCase() : "";
}

export function isValidEmailAddress(email: string): boolean {
  return email.length > 0 && email.length <= 320 && EMAIL_PATTERN.test(email);
}

export interface CallableAuthInfo {
  uid?: string;
  token?: Record<string, unknown>;
}

/**
 * Garante que o chamador de funções HTTPS Callable possui sessão autenticada,
 * pré-aprovada (`approved === true`) e com e-mail verificado (`email_verified === true`).
 */
export function assertCallerApproved(
  auth: CallableAuthInfo | undefined,
): string {
  const uid = auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Usuário não autenticado.");
  }

  const token = auth.token ?? {};
  if (token.approved !== true || token.email_verified !== true) {
    throw new HttpsError(
      "permission-denied",
      "Acesso restrito a contas pré-aprovadas e com e-mail verificado.",
    );
  }

  return uid;
}

export interface AllowedEmailSnapshot {
  exists: boolean;
  data(): Record<string, unknown> | undefined;
}

export interface AllowedEmailStore {
  getAllowedEmail(email: string): Promise<AllowedEmailSnapshot>;
  upsertAllowedEmail(params: {
    email: string;
    role: AllowedEmailRole;
    enabled: boolean;
    notes: string | null;
    actorUid: string;
  }): Promise<void>;
  deleteAllowedEmail(email: string): Promise<void>;
}

export function createFirestoreAllowedEmailStore(
  db: admin.firestore.Firestore,
): AllowedEmailStore {
  const collection = db.collection(ALLOWED_EMAILS_COLLECTION);
  return {
    async getAllowedEmail(email: string) {
      const snap = await collection.doc(email).get();
      return {
        exists: snap.exists,
        data: () => snap.data(),
      };
    },
    async upsertAllowedEmail({ email, role, enabled, notes, actorUid }) {
      const docRef = collection.doc(email);
      const nowTs = admin.firestore.Timestamp.now();
      await db.runTransaction(async (tx) => {
        const snap = await tx.get(docRef);
        const existingCreatedAt = snap.exists ? snap.data()?.createdAt : null;
        tx.set(docRef, {
          email,
          role,
          enabled,
          notes: notes ?? null,
          createdByUid: snap.exists
            ? (snap.data()?.createdByUid ?? actorUid)
            : actorUid,
          createdAt: existingCreatedAt ?? nowTs,
          updatedAt: nowTs,
        });
      });
    },
    async deleteAllowedEmail(email: string) {
      await collection.doc(email).delete();
    },
  };
}

export interface BlockingEvaluationResult {
  email: string;
  role: AllowedEmailRole;
  customClaims: {
    approved: true;
    role: AllowedEmailRole;
  };
}

/**
 * Avalia se um e-mail está pré-aprovado e ativo na coleção `allowed_emails`
 * para funções bloqueadoras (`beforeUserCreated` e `beforeUserSignedIn`).
 */
export async function evaluateBlockingAccess(params: {
  store: Pick<AllowedEmailStore, "getAllowedEmail">;
  email: unknown;
  mode: "create" | "signin";
}): Promise<BlockingEvaluationResult> {
  const normalized = normalizeEmail(params.email);
  if (!isValidEmailAddress(normalized)) {
    throw new HttpsError(
      "invalid-argument",
      "É necessário informar um endereço de e-mail válido.",
    );
  }

  const snap = await params.store.getAllowedEmail(normalized);
  const data = snap.exists ? snap.data() : undefined;

  if (!snap.exists || data?.enabled !== true) {
    const message =
      params.mode === "create"
        ? "Este e-mail não está pré-aprovado para cadastro. Solicite autorização ao administrador."
        : "Este e-mail não está autorizado ou teve o acesso desativado pelo administrador.";
    throw new HttpsError("permission-denied", message);
  }

  const role: AllowedEmailRole = data?.role === "admin" ? "admin" : "user";
  return {
    email: normalized,
    role,
    customClaims: {
      approved: true,
      role,
    },
  };
}

/**
 * Verifica se o e-mail de um usuário está atualmente habilitado na allowlist.
 */
export async function isEmailAllowedInStore(
  store: Pick<AllowedEmailStore, "getAllowedEmail">,
  rawEmail: unknown,
): Promise<boolean> {
  const normalized = normalizeEmail(rawEmail);
  if (!isValidEmailAddress(normalized)) return false;
  const snap = await store.getAllowedEmail(normalized);
  return snap.exists && snap.data()?.enabled === true;
}

export async function handleManageAllowedEmailRequest(params: {
  store: AllowedEmailStore;
  auth: CallableAuthInfo | undefined;
  requestData: Record<string, unknown>;
  syncAuthUserClaims: (
    email: string,
    claims: { approved: boolean; role: AllowedEmailRole },
  ) => Promise<void>;
}): Promise<{
  ok: true;
  action: "upsert" | "delete";
  email: string;
  role: AllowedEmailRole;
  enabled: boolean;
}> {
  const actorUid = assertCallerApproved(params.auth);
  const callerToken = params.auth?.token ?? {};
  if (callerToken.role !== "admin") {
    throw new HttpsError(
      "permission-denied",
      "Apenas administradores podem gerenciar acessos pré-aprovados.",
    );
  }

  const callerEmail = normalizeEmail(callerToken.email);
  if (!isValidEmailAddress(callerEmail)) {
    throw new HttpsError(
      "permission-denied",
      "Token de administrador sem e-mail válido.",
    );
  }

  const callerAllowSnap = await params.store.getAllowedEmail(callerEmail);
  const callerAllowData = callerAllowSnap.exists
    ? callerAllowSnap.data()
    : undefined;
  if (
    !callerAllowSnap.exists ||
    callerAllowData?.enabled !== true ||
    callerAllowData?.role !== "admin"
  ) {
    throw new HttpsError(
      "permission-denied",
      "Permissão de administrador revogada ou não encontrada.",
    );
  }

  const actionRaw = params.requestData.action;
  const action =
    actionRaw === "delete" ? "delete" : actionRaw === "upsert" ? "upsert" : null;
  if (!action) {
    throw new HttpsError(
      "invalid-argument",
      "Ação inválida. Utilize 'upsert' ou 'delete'.",
    );
  }

  const targetEmail = normalizeEmail(params.requestData.email);
  if (!isValidEmailAddress(targetEmail)) {
    throw new HttpsError(
      "invalid-argument",
      "Informe um endereço de e-mail válido.",
    );
  }

  const role: AllowedEmailRole =
    params.requestData.role === "admin" ? "admin" : "user";
  const enabled =
    params.requestData.enabled === undefined
      ? true
      : Boolean(params.requestData.enabled);

  const rawNotes = params.requestData.notes;
  let notes: string | null = null;
  if (rawNotes !== undefined && rawNotes !== null) {
    if (typeof rawNotes !== "string") {
      throw new HttpsError(
        "invalid-argument",
        "Observação deve ser um texto válido.",
      );
    }
    const trimmedNotes = rawNotes.trim();
    if (trimmedNotes.length > 200) {
      throw new HttpsError(
        "invalid-argument",
        "Observação não pode ultrapassar 200 caracteres.",
      );
    }
    notes = trimmedNotes.length > 0 ? trimmedNotes : null;
  }

  if (
    targetEmail === callerEmail &&
    (action === "delete" || !enabled || role !== "admin")
  ) {
    throw new HttpsError(
      "failed-precondition",
      "Não é possível remover, desativar ou rebaixar o próprio acesso de administrador.",
    );
  }

  if (action === "delete") {
    await params.store.deleteAllowedEmail(targetEmail);
    await params.syncAuthUserClaims(targetEmail, {
      approved: false,
      role: "user",
    });
    return {
      ok: true,
      action: "delete",
      email: targetEmail,
      role: "user",
      enabled: false,
    };
  }

  await params.store.upsertAllowedEmail({
    email: targetEmail,
    role,
    enabled,
    notes,
    actorUid,
  });
  await params.syncAuthUserClaims(targetEmail, {
    approved: enabled,
    role: enabled ? role : "user",
  });

  return {
    ok: true,
    action: "upsert",
    email: targetEmail,
    role,
    enabled,
  };
}
