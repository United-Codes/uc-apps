# Proposal: Oracle APEX GitHub App Gallery Skill

## Purpose

Create a reusable Codex skill in the user's profile that helps build and maintain
a public GitHub repository of Oracle APEX custom apps. The repository's root
`manifest.json` lists each app, and manifest URLs point to files served from
`raw.githubusercontent.com`.

This document describes the proposed skill behavior for review. It does not
create the skill or modify an app gallery repository.

## Intended skill scope

The skill should support two related tasks:

1. **Initialize a gallery repository** when a user identifies an existing
   repository that has no gallery structure yet. Create only the missing root
   manifest and app directory scaffolding needed for the requested app.
2. **Add an app to an existing gallery** by inspecting its current structure,
   adding the app's files under `custom-apps/<slug>/`, and adding or updating
   its entry in the root manifest without disturbing other entries.

The skill should operate on a local gallery checkout. For an application being
added after release, it should use the released application from its core
repository's `main` branch at the requested Git tag. If the core repository or
tag is not identified, ask for it rather than choosing a release. The skill
prepares local files and lets the person decide when to commit or push. It does
not change APEX instance settings as part of this workflow.

## Proposed repository layout

```text
<gallery-repository>/
├── manifest.json
└── custom-apps/
    └── <app-slug>/
        ├── icon.svg
        ├── readme.md
        ├── sql/
        │   ├── <app-name>.sql
        │   └── <app-name>.zip
        └── apexlang/
            ├── <application-alias>/  # raw APEXlang export structure
            │   └── ...
            └── <app-name>.zip        # ZIP of that export structure
```

The skill should inspect the repository and follow its established conventions
when present. The structure above is a starter shape, not a requirement to
reorganize existing app directories. Each new application must include both
export formats: the raw SQL export and its ZIP under `sql/`, and the raw
APEXlang export directory structure and its ZIP under `apexlang/`. The supplied
example places SQL files at the app root, while the current guide places them
under `sql/`; use `sql/` for new apps and preserve existing conventions for apps
already in the repository.

## Manifest format

The proposed manifest uses a top-level `customApps` array. Each entry has
`internalName`, `name`, `description`, `author`, `version`, `icon`, `url`,
`source`, and `zip` fields. Example:

```json
{
  "customApps": [
    {
      "internalName": "Poll",
      "name": "Polling Software",
      "description": "Ability to create polls.",
      "author": "Doug Gault with United Codes",
      "version": "1.0.0",
      "icon": "https://raw.githubusercontent.com/<OWNER>/<REPO>/main/custom-apps/poll/icon.svg",
      "url": "https://github.com/<OWNER>/<REPO>/tree/main/custom-apps/poll",
      "source": "https://raw.githubusercontent.com/<OWNER>/<REPO>/main/custom-apps/poll/sql/poll.sql",
      "zip": "https://raw.githubusercontent.com/<OWNER>/<REPO>/main/custom-apps/poll/sql/poll.zip"
    }
  ]
}
```

Raw GitHub URLs should use the repository owner, repository name, branch, and
actual relative file path. The `url` field should be a normal GitHub directory
URL. The manifest's `source` and `zip` fields must point only to the raw SQL
export and its ZIP in `sql/`. The APEXlang source tree and its ZIP are kept in
the repository for source access, but are not referenced in `manifest.json`
because APEX's manifest installer uses the SQL files. The skill should derive
these values from the local Git remote and branch where possible; if the remote
or target branch cannot be established, it must ask instead of inventing an
owner or repository name. It should preserve existing manifest entries and
validate JSON before finishing.

## Adding an application

When adding an app, the skill should:

1. Inspect the gallery manifest, app folders, Git remote, and current branch.
2. Identify the core application repository and requested release tag. Obtain
   the released app from that tag on the core repository's `main` branch.
3. Locate the SQL export and SQL ZIP, the raw APEXlang export directory and its
   ZIP, plus the icon and readme in the released app. Reuse those release
   artifacts rather than silently substituting files from another branch or
   tag.
4. Ask for required manifest metadata that is missing, including display name,
   description, author, and version. Do not apply defaults for missing values.
5. Create only missing directories and files. It may draft a readme or a
   manifest entry from supplied information, but should not fabricate SQL or
   APEXlang exports or claim an artifact exists when it does not. The APEXlang
   ZIP must contain the raw export directory structure.
6. Add one manifest entry whose `source` and `zip` URLs refer to the SQL files
   only, and match the actual path and branch.
6. Review the resulting file tree and manifest diff with the user.

For an existing application directory, the skill should not silently overwrite
files or rename folders. If a requested change would replace user content, show
the proposed change and ask before applying it.

## Initializing missing gallery files

If the repository is empty or lacks gallery scaffolding, the skill may create
`manifest.json`, `custom-apps/`, the requested app directory, and requested
starter text files. It should not create placeholder SQL/APEXlang exports or
ZIP files and present them as real application exports. A missing export or
real icon is a blocking input unless the user explicitly asks for a placeholder
asset. Both the raw APEXlang export and its ZIP are required for each new app.

If `manifest.json` already exists, preserve its other fields and entries. If it
uses a different manifest schema, inspect it and ask before converting it to
`customApps`.

## Validation and completion report

Before finishing, the skill should check that:

- `manifest.json` parses as JSON and has the expected top-level array;
- the new entry contains the required metadata and URL fields;
- every referenced file exists in the local checkout;
- each new app has both raw SQL plus SQL ZIP and raw APEXlang directory plus
  APEXlang ZIP;
- the APEXlang files are not added to the manifest;
- raw URLs correspond to the repository, branch, and file paths;
- existing manifest entries and unrelated app files remain intact.

Report files created or changed, any missing inputs, and checks that were not
possible locally. Do not claim that GitHub-hosted URLs are live unless the
repository has been pushed and the URLs were actually checked. Leave changes
uncommitted and do not push; the person decides when to commit and publish.

## Reference material to use when building the skill

- User-provided repository tree and `customApps` manifest example.
- `/Users/douggault/DEV/uc-apps/oracle-apex-custom-app-gallery-guide.md`,
  which explains the intended gallery setup and APEX registration workflow.
- `/Users/douggault/DEV/apex/docs/json/manifest.json` as a reference for
  Oracle's sample-app metadata and raw GitHub URL pattern. Its top-level
  `sampleApps` schema differs from the proposed custom gallery's `customApps`
  schema, so it should inform URL patterns rather than be copied wholesale.
- Relevant app artifacts in `/Users/douggault/DEV/apex/sample-apps/` for
  examples of SQL exports, ZIP files, readmes, icons, and APEXlang source.

The skill should use only the relevant portions of the APEX repository as
examples; it should not copy Oracle's full sample-app tree or assume all gallery
apps use the same packaging layout.

## Decisions to confirm before creating the skill

## Decisions confirmed

- `uc-apps` is the intended repository for this proposal.
- New apps include SQL export files under `sql/` and the APEXlang raw export
  directory plus ZIP under `apexlang/`.
- The manifest points only to the SQL export and SQL ZIP.
- For released apps, use the requested tag on the core repository's `main`
  branch. Ask for the repository or tag when missing.
- Ask for missing manifest metadata; do not assume defaults.
- Prepare files in the local gallery checkout and leave commit/push decisions to
  the person using the skill.
- Install the skill at the top-level profile skills location,
  `~/.codex/skills/`.

No behavior decisions remain outstanding before creating the skill.
