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

The APEX application is in `custom-apps/ords-rest-workshop/`
Its database API is the `RWS_REST_WS` package and is contained in the supporting objects.


# Installation 

Download either the APEXLang or SQL zip file from the appropriate directory. 
All supporting objects are contained within the APEX application. 

# Post Installation Usage Notes: 

There are basically two ways to deploy and use this application 

_**1. Install once per Workspace where you have ORDS REST Services to manage.**_

This is the "easy way" but if there are new versions of the app, you'll
have to upgrade every workspace separately.

_**2. Install in a single workspace, assign all schemas where REST services occur to that workspace.**_

In my opinion this is a better way as there is only one place per 
APEX Instance to go to manage your REST services. 

Note however that you'll have to use the `Administration` node in the tree to do the following:

 - **Create Public Synonym** - Create a public synonym for the RWS_REST_WS package so that other schemas can see it
 - **Grant Execute Privileges** - Grants execute on the package to a given schema.

Both of these actions are available in the `Administration` interface. 

Note that even if other schemas are assigned to the workspace, they 
will not show up in the select list until the two above actions are complete. 

# Using the `manifest.json` file to add these apps to your APEX instance's Custom Apps gallery

If you want this app (and the others that may reside in this repository) to be available in the `Custom Apps` section of the `Application Gallery` in your APEX Instance, you can do so using the following steps. 

1. Log in to the APEX Instance Administration interface.
2. Go to the `Manage Instance` section
3. Click on the `Instance Settings` link
4. Scroll down to the `Application Gallery` section of the page
5. Paste the link to the raw `manifest.json` file on a new line after the core Oracle APEX manifest line. 
The raw URL is `https://raw.githubusercontent.com/United-Codes/uc-apps/refs/heads/main/manifest.json`
