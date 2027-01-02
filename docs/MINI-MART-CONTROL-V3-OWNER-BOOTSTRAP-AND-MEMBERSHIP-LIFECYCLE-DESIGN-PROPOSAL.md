# Mini-Mart Control V3 — Owner Bootstrap and Membership Lifecycle Design Proposal

**Status:** Proposed detailed design; DD-02 and DD-13 remain OPEN — NOT APPROVED.  
**Target branch:** `product-kit-foundation`  
**Authority baseline:** `docs/MINI-MART-CONTROL-V3-PRODUCT-REQUIREMENTS-AND-ACCEPTANCE.md`  
**Decision register:** `docs/MINI-MART-CONTROL-V3-DETAILED-DESIGN-DECISION-REGISTER.md`  
**Related architecture:** `docs/MINI-MART-CONTROL-V3-TECHNICAL-ARCHITECTURE-AND-IMPLEMENTATION-READINESS-PLAN.md`

## 1. Purpose and boundaries

This proposal expands two unresolved decisions that are prerequisites for safe multi-business onboarding:

- **DD-13 — Owner bootstrap:** how a newly registered business receives its first legitimate owner.
- **DD-02 — Membership lifecycle:** who may invite, activate, suspend, remove and change the roles of people belonging to a business.

The proposal defines options, trust boundaries, lifecycle states, abuse cases and acceptance criteria. It does not select an option on the user's behalf.

This is documentation only. It is not a database schema, migration, SQL plan, executable implementation, test implementation, or authorization to inspect or modify Supabase or production systems.

## 2. Existing approved policy that must remain intact

The following decisions are already approved and are not reopened here:

1. Mini-Mart is a reusable multi-business product. Each business has an independent tenant boundary.
2. Managers may manage products and void completed sales with a mandatory reason and audit trail. Critical settings and backup restore are owner-only.
3. Staff see only their own sales and expenses. Managers and owners see shop-wide sales and expenses.
4. A complete stock movement ledger is required in the first release.
5. Cash tender/change, staff-recorded POS and bank transfer, split payment allocations, and the distinction between recorded and independently verified settlement are required.
6. Backup export and restore are owner-only and must preserve operational history while validating business ownership and integrity.

Membership and role administration remains owner-only as the current baseline. Delegating invitations to managers is not approved.

## 3. DD-13 — First-owner bootstrap

### 3.1 Decision question

When a person creates a new business, what evidence and atomic process establish that person as its first owner?

The system must not allow a caller to become an owner merely by submitting a business ID, a role value, a user ID, or a client-side onboarding flag.

### 3.2 Options

**Option A — Verified creator becomes initial owner (recommended for review)**

A signed-in, verified account creates a new business through one server-authoritative operation. The operation creates the business and its initial owner membership as one indivisible transaction. The caller identity is taken from the authenticated session, not from a client-supplied actor ID.

Advantages:
- Straightforward self-service onboarding.
- Avoids an ownerless business after partial completion.
- Gives a clear first-owner event for audit and support.

Risks and conditions:
- Account verification must be strong enough for the product's risk level.
- The operation must be idempotent or safely reject ambiguous retries.
- Business creation must not accept an arbitrary initial owner identity.
- Abuse controls may be needed for automated or mass business creation.

**Option B — Invitation or administrator provisioned owner**

A trusted platform administrator or pre-authorized invitation establishes the initial owner.

Advantages:
- Stronger control over who may create a tenant.
- May suit a managed or business-to-business onboarding model.

Risks and conditions:
- Requires a trusted administrative workflow and support process.
- Creates operational dependency on the platform operator.
- The authority, identity verification and recovery process must be explicitly defined.

**Option C — Claim an existing business**

A person requests ownership of an already existing business record.

This is not equivalent to creating a new business. It requires separate evidence of legal or operational control, conflict handling where an owner already exists, review/audit, and a safe recovery process. A business name, email-domain match, guessed identifier or possession of an unverified invitation must not alone grant ownership.

### 3.3 Proposed trust and transaction rules

These are proposed safeguards, not approved implementation details:

- Derive the actor from the authenticated server-side identity.
- Require the account state and verification level specified by the eventual onboarding policy.
- Create the business and initial owner membership atomically: both persist, or neither persists.
- Enforce the one-time bootstrap condition server-side; do not rely on a disabled button or browser state.
- Reject attempts to attach an existing business to a new creator through the ordinary create-business path.
- Do not accept client-supplied role, owner user ID, membership status, or privileged flags as authoritative.
- Record a server-generated audit event containing the business, authenticated actor, event type and server timestamp.
- Make retries deterministic. A repeated request must not create duplicate businesses or multiple initial owners.
- Define what happens if the authenticated account is disabled, deleted, or compromised during onboarding.
- Keep ownership transfer separate from initial bootstrap; it must not be implemented as an ordinary role edit.

### 3.4 Required lifecycle concepts

A proposed new-business lifecycle is:

1. **Account authenticated:** the user has a valid authenticated session.
2. **Eligibility checked:** the server evaluates account verification and onboarding eligibility.
3. **Business creation requested:** the request is validated and assigned an idempotency identity or equivalent duplicate protection.
4. **Business and owner membership committed:** both records and the bootstrap audit event are committed atomically.
5. **Owner onboarding complete:** the owner can access only the newly created business and its permitted data.
6. **Recovery or support path:** failed or ambiguous onboarding can be reconciled without granting a second owner or exposing another tenant.

The precise account-verification threshold and abuse controls remain open.

### 3.5 DD-13 acceptance criteria

Any selected option must satisfy the applicable criteria:

- A user cannot create an owner membership for another arbitrary user.
- A user cannot promote themselves in an existing business by changing request fields.
- An unauthenticated caller cannot create a business or owner membership.
- A business cannot be left in a partially committed state with no valid owner because of a failed bootstrap transaction.
- Retrying the same creation request cannot create duplicate businesses or owner memberships.
- A creator cannot claim an existing tenant through the new-business path.
- Two concurrent bootstrap requests cannot create conflicting first-owner outcomes.
- Owner identity and bootstrap events are auditable.
- Business A's onboarding cannot expose Business B's records or membership.
- A recovery path exists for interrupted or ambiguous onboarding and does not bypass authorization.

**DD-13 status: OPEN — NOT APPROVED.**

## 4. DD-02 — Membership and role lifecycle

### 4.1 Decision question

Should membership administration remain strictly owner-only, or may managers perform a limited invitation function?

The existing approved role policy gives owners membership and role authority as the baseline. The exact delegation boundary is not yet approved.

### 4.2 Options

**Option A — Owner-only membership administration (recommended for first-release review)**

Only the owner can invite, activate, suspend, remove and change the roles of members. Managers may communicate a staffing need to the owner but cannot issue invitations or mutate membership.

Advantages:
- Smallest privilege surface.
- Clear accountability for role assignment.
- Avoids managers promoting users or inviting unauthorized managers/owners.

Trade-off:
- The owner is a bottleneck for routine staff onboarding.

**Option B — Managers may invite staff only**

The owner remains solely responsible for role changes, suspension/removal, manager invitations and ownership transfer. A manager may invite a person only into the staff role, subject to owner-configured limits and audit.

Additional safeguards would be required:
- The manager cannot choose a different role or alter the invitation's role after issuance.
- The invitation is scoped to exactly one business and one permitted role.
- The invitation expires and can be used only once.
- The manager cannot invite themselves, change their own role, or bypass membership limits.
- The owner can review, revoke and audit manager-issued invitations.
- Any change to the permitted invitation policy is owner-only.

**Option C — Broad manager membership administration**

Managers may invite, suspend or change roles within a defined scope.

This materially expands privilege and is not recommended for the first release without a separate threat model, escalation analysis and explicit approval. It risks privilege escalation, manager lockout or owner displacement if the rules are incomplete.

### 4.3 Proposed membership states

The following state model is proposed for review:

- **Invited:** a business-scoped invitation exists but has not been accepted.
- **Active:** the invited account has accepted and has an active membership with one approved role.
- **Suspended:** access is temporarily disabled; historical records remain attributable.
- **Removed:** membership access is revoked; historical records and audit attribution remain.
- **Expired or revoked invitation:** the invitation can no longer be accepted.

An invitation is not itself an active membership. A suspended or removed member must not retain access through an old browser session, cached business context, direct API call or previously issued token beyond the defined revocation behavior.

### 4.4 Proposed invitation lifecycle

1. An authorized owner (or, only if Option B is approved, a manager for staff-only invitations) starts an invitation.
2. The server checks the actor's active role in the target business.
3. The server validates the target role against the actor's permitted invitation scope.
4. The server creates a single-business, expiring invitation with a cryptographically strong, non-guessable acceptance mechanism.
5. The invitee authenticates and accepts the invitation.
6. The server revalidates invitation status, expiry, business, role, and current authorization policy at acceptance time.
7. The server creates or activates the membership without accepting client-supplied privilege fields.
8. The invitation is consumed atomically and an audit event is recorded.
9. The invitee's access is restricted to the business and role granted.
10. Revocation, suspension, removal or role change invalidates the affected access according to the approved session-revocation policy.

### 4.5 Proposed role-change and last-owner safeguards

- Only the owner may assign or change roles under Option A or B.
- A manager must never promote themselves or another member to manager or owner.
- The ordinary membership workflow must not transfer ownership.
- The system must not permit removal, suspension or demotion of the last active owner without a separately authorized ownership-transfer or recovery procedure.
- A business must not be left without an active owner through concurrent requests.
- Ownership transfer must require re-authentication or another suitably strong confirmation mechanism, plus an audit event and notification policy.
- No backup restore may import or overwrite membership roles, owner identity, invitations, sessions or privileged grants.

These are proposed safety requirements. The final confirmation and recovery process remains a decision.

### 4.6 DD-02 acceptance criteria

- Staff cannot invite, activate, suspend, remove or change roles for any member.
- Under Option A, managers cannot perform any membership mutation, including by direct API/RPC call.
- Under Option B, managers can issue only the specifically permitted staff invitations; they cannot assign manager or owner roles.
- A caller cannot alter the target business, invitee, role, expiry or invitation status after authorization in a way that escapes the server's policy.
- Invitations are single-use, expire, can be revoked, and are scoped to one business.
- Accepting an invitation rechecks authorization and invitation validity at acceptance time.
- A member of Business A cannot use an invitation or membership identifier to access Business B.
- Suspended and removed memberships lose protected access, including through direct record access and stale client state.
- Role changes are audited with actor, target member, business, previous role, new role, reason where required, and server timestamp.
- The system prevents removal or demotion of the last active owner through ordinary membership operations.
- Concurrent membership changes cannot create two conflicting owners or leave a business ownerless.
- Historical sales, expenses, stock movements and audit records remain attributable after membership removal.

**DD-02 status: OPEN — NOT APPROVED.**

## 5. Cross-cutting abuse and failure cases

Any implementation proposal must explicitly address:

| Threat or failure | Required design response |
|---|---|
| Client forges `role=owner` or `user_id` | Ignore client authority claims; derive identity and permissions server-side |
| User substitutes another business ID | Validate active membership and tenant scope on every operation |
| Invitation token is guessed or reused | Strong unguessable token, expiry, one-time consumption and revocation |
| Invitation is accepted after role policy changes | Revalidate the current policy at acceptance |
| Manager attempts privilege escalation | Enforce role limits at the server/data boundary |
| Owner is removed during concurrent requests | Serialize or otherwise safely constrain last-owner changes |
| Browser retains data after suspension/removal | Revoke access server-side and clear client-side business state |
| Duplicate onboarding request | Idempotency or equivalent deterministic duplicate prevention |
| Partial business creation | Atomic business, membership and audit commit |
| Account compromise | Defined recovery, notification and ownership-transfer controls |
| Backup attempts to add privileged users | Exclude identity and privileged membership from restore payloads |

## 6. Dependencies and decision order

Recommended review order:

1. Decide DD-13 owner bootstrap model.
2. Decide DD-02 membership administration option.
3. Decide DD-03 critical-settings allowlist and ownership-transfer classification.
4. Decide DD-12 audit and membership-history retention.
5. Define account verification, session revocation, notification and recovery requirements.
6. Only after decisions are approved, translate them into implementation-specific authorization and acceptance requirements.

DD-13 and DD-02 are logically connected. The system cannot safely delegate membership administration until it can reliably establish and preserve the initial owner.

## 7. Explicit decisions required

No decision is made by this document. The following are the review points:

| Decision ID | Proposed option for consideration | Alternatives still open | Status |
|---|---|---|---|
| DD-13 — Initial owner | Option A: verified creator becomes initial owner through atomic business + membership creation | Option B: administrator/invitation provisioned owner; Option C: separate existing-business claim process | OPEN — NOT APPROVED |
| DD-02 — Membership administration | Option A: owner-only membership administration for first release | Option B: managers may invite staff only; Option C: broader manager administration | OPEN — NOT APPROVED |

A later approval must identify the exact option and any modifications. A general instruction to continue work does not approve either option.

## 8. Implementation and authorization boundary

This document does not authorize:

- executable application or parser code;
- test code or test execution;
- dependency installation;
- CI or workflow changes;
- SQL, schema changes, migrations or Supabase/database access;
- production configuration or data changes;
- merge, release or deployment;
- paid infrastructure or services.

Those actions require separate, explicit authorization within their applicable scope. All recommendations in this proposal remain non-binding until explicitly approved.

## 9. Review outcome

**Document outcome:** proposed detailed design recorded.  
**DD-02:** OPEN — NOT APPROVED.  
**DD-13:** OPEN — NOT APPROVED.  
**Implementation readiness:** unchanged; this document does not establish implementation readiness.  
**Next documentation dependency:** after the user resolves or amends DD-13 and DD-02, update the decision register and prepare the corresponding authorization, lifecycle and recovery acceptance specification.