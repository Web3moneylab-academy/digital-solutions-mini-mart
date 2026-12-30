# Customer-hosted Mini-Mart configuration

The reusable kit does not contain or fall back to the DIGITAL SOLUTIONS production Supabase project.

## Configure your own project

1. Create and configure a Supabase project dedicated to this shop or customer.
2. Copy `config.example.js` to `config.js`.
3. Set `url` to that project's Project URL and `publishableKey` to its publishable (anon) key.
4. Keep `config.js` out of shared source control when it contains a customer-specific project reference. Do not place a service-role key or database password in browser code.
5. Deploy the app and the customer-owned `config.js` file together.

If configuration is absent or invalid, the app stops before creating a Supabase client. It never falls back to a DIGITAL SOLUTIONS project.

## First-release scope

Backup and restore controls are intentionally removed from the first customer-hosted release. Do not treat the browser's previously available partial export as a complete backup. Use a separately reviewed, customer-owned backup process before relying on production data.

Checkout supports cash, POS, bank transfer and other payment methods. The database/API must also accept and validate the `other` value before release.
