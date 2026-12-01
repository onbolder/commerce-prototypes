# Bolder checkout demos

Reference integrations for Bolder's headless checkout API: SuperIndex Tours, DevConf 2026, Nomad Desk, Andes Fiber, LPG Gas, Window Configurator, Kitchen Countertops, Custom Prints.

Live: https://prototypes.onbolder.com

## Run

```bash
cp .env.example .env   # add your token and shop subdomain
bundle install
bundle exec rackup     # http://localhost:9292/checkout/tours
```

Demos are at `/checkout/tours`, `/checkout/conference`, `/checkout/coworking`, `/checkout/utility`, `/checkout/gas`, `/checkout/windows`, `/checkout/counters`, `/checkout/prints`.

The demos load Bolder's embedded checkout from the `bolder-checkout` npm package
(via unpkg), so the full flow works with a real token and shop.

## License

Mozilla Public License 2.0, see `LICENSE`. This repository is generated from Bolder's
private development repository; please open issues here rather than PRs.
