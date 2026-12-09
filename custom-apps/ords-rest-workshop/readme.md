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

The APEX application is in [`custom-apps/ords-rest-workshop/`](custom-apps/ords-rest-workshop).
Its database API is the `RWS_REST_WS` package and is contained in the supporting objects.


# Installation 

Download either the APEXLang or SQL zip file from the appropriate directory. 
All supporting objects are contained within the APEX application. 
