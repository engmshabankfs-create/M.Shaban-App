# M.Shaban

The customer-service build for **M.Shaban App**. A staff member signs in with a
username and a password — no email, no service-account key — and can look at the
subscribers, add one, suspend or reactivate one, move the end date and change the
packages that staff member is allowed to touch.

Everything goes to Firestore as the signed-in staff account, so the published
security rules decide what is possible, not this screen.

## What it does

- **Sign in** — username and password only. The Firebase email is derived from
  the username with the same rule the admin app uses, and never shown.
- **Devices** — the account registers the device it opens on; when the number the
  admin set is reached, another device is refused with a plain message. The
  registration is a single append to `staff/{uid}.devices`, checked by the rules.
- **Subscribers** — every subscriber with name, username, packages, state, end
  date and days left, plus search.
- **Add** — name, username, password, packages (only the allowed ones), end date
  and device count. Creates the sign-in account through the public sign-up
  endpoint and the subscription document as the staff member; the rules refuse
  anything outside the allowed packages.
- **Suspend / reactivate** — writes `active` on the document, which the rules
  already use to gate every content read.
- **Date** — +1 month, +3, +6, +1 year, −1 month, or an exact date.
- **Packages** — only the ones the admin ticked for this account.
- **Activity** — every action lands in `adminLog` with `by = "<name> (<username>)"`,
  which is exactly what the rules require.
- **Test mode** — every button works, nothing is written.

There is no delete anywhere, no package keys, no courses and no rules editor in
this build.

## Run it

Unzip anywhere and double-click `M.Shaban.cmd`. It opens in its own window
through Edge (or Chrome) in app mode with its own profile in `data/`.

```
python3 build.py        # writes dist/M.Shaban/
```

## Layout

```
src/index.html      shell template
src/app.css         design (same palette as the admin app)
src/i18n.js         every string, Arabic and English
src/core.js         config, dates, Auth and Firestore over REST
src/actions.js      state, device registration, every action
src/ui.js           the screens
fonts/              Cairo Regular + SemiBold (embedded at build time)
packaging/          the .cmd launcher and README.txt that ship with the app
```

## Decisions

- **No service-account key.** The staff build cannot hold one; it signs in as the
  person and the rules do the guarding.
- **The device list is server-side.** A staff member cannot free a slot or change
  their own limit; only the admin app can, and it logs it.
- **Nothing destructive.** Suspend is the strongest action here.
