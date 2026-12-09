# United Codes APEX Custom Apps

This repository hosts Oracle APEX applications for the **Custom Apps** section
of an APEX instance's Application Gallery. The root [`manifest.json`](manifest.json)
lists the available apps and points to their icons, descriptions, and SQL
installation files.

## Add the gallery to an APEX instance

Add this raw manifest URL to the Application Gallery section of APEX Instance
Settings:

<https://raw.githubusercontent.com/United-Codes/uc-apps/refs/heads/main/manifest.json>

In APEX Instance Administration, open **Manage Instance** → **Instance
Settings**, find **Application Gallery**, and add the URL on a new line. The
gallery should then appear in App Builder's Custom Apps section. APEX instance
administration access is required to configure the gallery.

## Available apps

| App | Description | Files |
| --- | --- | --- |
| [ORDS REST Workshop](custom-apps/ords-rest-workshop/readme.md) | Explore and manage ORDS REST services from an APEX workspace. | [SQL export](custom-apps/ords-rest-workshop/sql/ords-rest-workshop.sql) · [SQL ZIP](custom-apps/ords-rest-workshop/sql/ords-rest-workshop_sql.zip) · [APEXlang source](custom-apps/ords-rest-workshop/apexlang/ords-rest-workshop/) · [APEXlang ZIP](custom-apps/ords-rest-workshop/apexlang/ords-rest-workshop_apexlang.zip) |

See each app's README for installation and usage instructions.

## Repository layout

```text
manifest.json
custom-apps/
└── <app-slug>/
    ├── readme.md
    ├── icon.png
    ├── sql/       # APEX SQL export and ZIP
    └── apexlang/  # APEXlang source and ZIP
```

The manifest uses the `customApps` array. Each entry describes one app and
provides its display name, version, icon, repository page, SQL export, and SQL
ZIP. Keep the manifest paths and URLs aligned with files in `custom-apps/` when
adding or updating an app. APEXlang exports are included in the repository for
source access; the manifest's installation links point to SQL exports.

## Using the `manifest.json` file to add these apps to your APEX instance's Custom Apps gallery

If you want this app (and the others that may reside in this repository) to be available in the `Custom Apps` section of the `Application Gallery` in your APEX Instance, you can do so using the following steps. 

1. Log in to the APEX Instance Administration interface.
2. Go to the `Manage Instance` section
3. Click on the `Instance Settings` link
4. Scroll down to the `Application Gallery` section of the page
5. Paste the link to the raw `manifest.json` file on a new line after the core Oracle APEX manifest line. 
The raw URL is `https://raw.githubusercontent.com/United-Codes/uc-apps/refs/heads/main/manifest.json`

## License

This repository is distributed under the [MIT License](LICENSE). Individual
applications may include additional notices or license terms in their folders.
