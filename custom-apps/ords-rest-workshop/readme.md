# ORDS REST Workshop for APEX

ORDS REST Workshop is an Oracle APEX application for exploring and managing
Oracle REST Data Services (ORDS) REST services from an APEX workspace. It
provides a UI for common ORDS REST tasks and includes sample REST resources for
learning and testing.

## What the application does

Use the workshop to:

- Enable or disable REST access for a schema and its database objects.
- Create and manage ORDS modules, resource templates, handlers, privileges,
  and roles.
- Review enabled objects and schema settings, including URL mappings and
  authorization options.
- View OpenAPI documentation for REST services.
- Create and manage pre-authenticated requests.
- Install or remove the sample EMP and DEPT data and sample HR REST service.

The APEX application is in [`apex/ords-rest-workshop/`](apex/ords-rest-workshop/).
Its database API is the `RWS_REST_WS` package in
[`database/packages/`](database/packages/).

## Repository contents

- `apex/` — APEX source for the application and its shared components.
- `database/packages/` — the `RWS_REST_WS` PL/SQL package specification and body.
- `docs/` — setup instructions, APEX notes, and project workflow guidance.
- `tests/` — utPLSQL and Playwright test scaffolding.
- `tools/` — APEX import/export/validation, source checks, and verification
  scripts.

## Install the database package

Database objects are maintained as files under `database/`. Edit the files
there first, then run the install script from the filesystem against a local or
dev schema:

```sh
sql -name <APEX_CONN> @database/install.sql
```

The package files and install script are the database source of truth. This
repository does not use SQLcl Projects.
