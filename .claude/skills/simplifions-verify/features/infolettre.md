# Infolettre

Every public page shows, above the footer, the DSFR block « Abonnez-vous à notre lettre d’information »: an e-mail field and a `S’abonner` button. A valid address asks Brevo to send a confirmation e-mail (double opt-in); the visitor comes back to the block of the page they were reading, with a message under the field. The link in Brevo's e-mail leads to `/infolettre/confirmee`, which brings the visitor to the home page with a confirmation message. The block is absent from the administration and from the admin login page.

## Sub-features

- `bloc` — the block sits right above the footer, on every public page.
- `clavier` — Tab goes from the field to `S’abonner`; the hidden trap field takes no focus.
- `adresse-mal-ecrite` — the browser refuses a malformed address before sending.
- `echec` — Brevo unreachable (no Brevo credentials in development): back to the block, error message, focus on the field.
- `champ-piege` — a robot that fills the trap field gets the same message as a visitor, nothing sent to Brevo.
- `limite` — the 4th sending in a minute from the same address gets « Trop de demandes ».
- `mobile` — at 375 px the block fits the width.
- `confirmation` — `/infolettre/confirmee` brings the visitor to the home page, which confirms the subscription.
- `admin` — no block on `/admin/connexion` nor in `/admin`.

## How to get to it (user POV)

- Scroll to the bottom of any public page (`/`, `/demarches`, `/solutions/<slug>`, `/articles/<slug>`), above the footer.
- `/infolettre/confirmee`: the link of Brevo's confirmation e-mail; no page of its own, it redirects to `/`.
- Anyone, no login.

## Driving it with Capybara

Drive: `features/infolettre.rb` (SKILL.md § Drive).

Preconditions: baseline; **no `brevo` entry in the development credentials** (the drive stops otherwise: it must never call Brevo); a fresh drive container, since the sending limit counts in the server's memory.

- **Block.** `/demarches` at 1280 wide: heading `Abonnez-vous à notre lettre d’information` inside `#infolettre`, whose next element is the footer.
- **Keyboard.** Focus `Votre adresse e-mail (ex. : nom@example.com)`, press Tab: the focused element is the `S’abonner` button.
- **Malformed address.** Type `nom@`, click `S’abonner`: the page stays, no hash, the field reports itself invalid.
- **Brevo unreachable.** Type `verif@example.com`, click `S’abonner`: back on `/demarches#infolettre_email`, the block says `L’inscription n’a pas pu se faire. Réessayez dans quelques minutes.`, the field focused (the anchor gives it focus) and not marked invalid: the address is well written.
- **Trap field.** Fill the field named `infolettre[reference]` by script, type `robot@example.com`, click `S’abonner`: the block says `Si l’adresse est valide, vous allez recevoir un e-mail pour confirmer votre inscription.`
- **Limit.** Third sending: the failure message again; fourth: `Trop de demandes en peu de temps : réessayez dans une minute.`
- **Mobile.** `/demarches` at 375 wide: the block's heading and button visible, no horizontal scroll.
- **Confirmation.** `/infolettre/confirmee` lands on `/`, with the alert `Votre inscription est confirmée` at the top of `main`.
- **Admin.** `/admin/connexion`, then logged in `/admin`: no `#infolettre`.
- **Proof.** `tmp/verify/infolettre/`: `<browser>-bloc.png`, `-adresse-mal-ecrite.png`, `-echec.png`, `-champ-piege.png`, `-limite.png`, `-mobile.png`, `-confirmation.png`, `-admin.png`, and `read-back.txt`.

## Gotchas

- The success message after a real Brevo call is not driven: development has no Brevo key, and a drive never sends a real e-mail. The request specs cover it with a stubbed Brevo.
- The form leaves Turbo on purpose (a fetch redirect drops the `#infolettre_email` anchor, which focuses the field): wait for the hash, not for a Turbo event.
- The sending limit is per IP and per server process: run the checks in order, in one container; a second drive in the same container would start « Trop de demandes » too early.
