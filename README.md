# Heroku Buildpack: Microsoft ODBC Driver 18

A minimal LaunchPadLab-owned classic Heroku buildpack for installing Microsoft's
ODBC Driver 18 for SQL Server on the Heroku-26 stack.

The buildpack does not contain or redistribute Microsoft binaries. Each build
downloads the exact official Ubuntu 26.04 package from `packages.microsoft.com`
and verifies its pinned SHA-256 digest before extraction.

## Pinned dependency

- Package: `msodbcsql18_18.7.2.1-1_amd64.deb`
- Source:
  `https://packages.microsoft.com/ubuntu/26.04/prod/pool/main/m/msodbcsql18/msodbcsql18_18.7.2.1-1_amd64.deb`
- SHA-256:
  `f0bb0a444835c4d8c42d6ffda12897ebabbfcfea8c29d013fe730532ce68d972`
- Microsoft signing-key fingerprint:
  `AA86F75E427A19DD33346403EE4D7792F748182B`

CI verifies that the package pin matches Microsoft's signed Ubuntu repository
metadata.

## Requirements

- Heroku-26 classic/Cedar stack
- amd64 architecture
- `ACCEPT_EULA=Y` in the Heroku app configuration
- unixODBC runtime and development packages installed by an earlier buildpack
- `libgssapi-krb5-2`, as required by Microsoft's Linux installation guidance

For an app using `heroku-community/apt`, its `Aptfile` should contain:

```text
libgssapi-krb5-2
odbcinst
unixodbc
unixodbc-dev
```

## Usage

Accept Microsoft's license:

```bash
heroku config:set ACCEPT_EULA=Y --app your-app
```

Configure the buildpacks in this order, pinning this buildpack to a reviewed
commit SHA:

```bash
heroku buildpacks:set heroku-community/apt --index 1 --app your-app
heroku buildpacks:add \
  "https://github.com/LaunchPadLab/heroku-buildpack-msodbcsql18.git#<reviewed-commit-sha>" \
  --index 2 \
  --app your-app
heroku buildpacks:add heroku/ruby --index 3 --app your-app
```

After deployment, verify registration and application connectivity:

```bash
heroku run 'odbcinst -q -d -n "ODBC Driver 18 for SQL Server"' --app your-app
heroku run bin/rails fabric:test_connection --app your-app
```

## Installation behavior

`bin/compile`:

1. rejects unsupported stacks and architectures;
2. requires explicit EULA acceptance;
3. downloads or reuses the exact package from the Heroku build cache;
4. verifies the pinned SHA-256 digest;
5. extracts the package into the application slug without root access;
6. preserves Microsoft's license and notices;
7. checks dynamic-library dependencies; and
8. installs a `.profile.d` script that registers the driver through
   `ODBCSYSINI` at dyno startup.

A missing dependency, altered package, or unexpected package layout fails the
build.

## Updating the driver

Driver upgrades must be reviewed changes:

1. confirm support for Ubuntu 26.04 in Microsoft's release notes;
2. obtain the exact package version, path, and digest from Microsoft's signed
   Ubuntu repository metadata;
3. update `lib/package.sh`;
4. run CI and review the package release notes and license;
5. deploy the new commit to staging and verify Fabric connectivity and a normal
   sync; and
6. pin applications to the reviewed commit SHA.

Do not point applications at this repository's moving `main` branch.

## Licensing

The MIT license in this repository covers only LaunchPadLab's buildpack scripts.
Microsoft ODBC Driver 18 is separately licensed under the license included in
Microsoft's package at:

```text
.microsoft/usr/share/doc/msodbcsql18/LICENSE.txt
```

By setting `ACCEPT_EULA=Y` and using the driver, the application owner accepts
Microsoft's terms. This repository does not grant rights to Microsoft software
or trademarks.

## Security

See [SECURITY.md](SECURITY.md) for supply-chain controls and private
vulnerability reporting.
