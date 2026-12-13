## HYVOR DEVELOPMENT

This is the starting point of developing HYVOR products. This repository contains the scripts and shared services to run them together. The components are separate git repositories that are cloned into this directory (and ignored by this repository) when you first run them.

| Repository   | Description                             | Open-source? |
| ------------ | --------------------------------------- | ------------ |
| **Products** |                                         |              |
| `talk`       | Hyvor Talk, commenting platform         | No           |
| `blogs`      | Hyvor Blogs, blogging platform          | No           |
| `post`       | Hyvor Post, newsletter platform         | No           |
| `relay`      | Hyvor Relay, email sending API          | Yes          |
| `agora`      | Hyvor Agora, community platform (WIP)   | No           |
| **Meta**     |                                         |              |
| `core`       | hyvor.com, provides auth, billing, etc. | No           |
| `internal`   | Hyvor Internal, PHP library             | Yes          |
| `design`     | Hyvor Design, design system             | Yes          |

## First Time Setup

### Step 0: Pre-requisites

-   [Git](https://git-scm.com/downloads)
-   [Docker](https://docs.docker.com/engine/install/)
-   [mkcert](https://github.com/FiloSottile/mkcert) (make sure to run `mkcert -install` to install the root CA)

### Step 1: Clone the Repository

Create a new directory for HYVOR development, if you don't have one already:

```shell
mkdir hyvor/dev
cd hyvor/dev
```

All below commands are to be run in this directory.

Clone this repository:

```shell
git clone https://github.com/hyvor/dev .
```

It contains no components. `./run <component>` clones `hyvor/<component>` (and the `internal` and `design` libraries) the first time you run it. Private repositories need access to the HYVOR organization (HYVOR employees only).

### Step 2: Init

Run the following command to initialize the project. You only need to run this once.

```shell
./init
```

This command:

-   Generates SSL certificates for the development server using `mkcert`.
-   Creates the docker network `hyvor-network`.
-   Creates data directories for the shared services.

### Step 3: Run

Once init is done, you can run services and components.

#### 3.1: Start the services

These are the shared development services used by all components. To run all services, run:

```shell
./services
```

It starts the following services:

1. Traefik
    - Proxy for `*.hyvor.localhost`
2. Postgres
    - ```
      DATABASE_URL="postgresql://postgres:postgres@hyvor-service-pgsql:5432/database_name"
      ```
    - Available on the host at `localhost:54321` if needed (for example, to connect to it using Tableplus).
3. Mailpit
   - For email testing
   - ```
     MAILER_DSN=smtp://hyvor-service-mailpit:1025
     ```
4. SeaweedFS
   - Local S3
   - ```
     S3_ENDPOINT=http://hyvor-service-seaweedfs:8333
     S3_REGION=us-east-1
     S3_BUCKET=default
     S3_KEY=
     S3_SECRET=
     ```

The following services can be started optionally by running `./services --monitoring`:

| Service    | URL                                                        | Docker host, Username, Password          |
| ---------- | ---------------------------------------------------------- | ---------------------------------------- |
| Grafana    | [http://grafana.localhost](http://grafana.localhost)       | hyvor-service-grafana:3000, admin, admin |
| Prometheus | [http://prometheus.localhost](http://prometheus.localhost) | hyvor-service-prometheus:9090, -         |

#### 3.2: Start one or more components

Supported components: `core`, `talk`, `blogs`, `post`, `relay`, `internal`.

To run a specific component, run:

```shell
./run core
```

If you want to run another component, you can run it like this in a new terminal:

```shell
./run talk
```

If the component is not available locally, it is cloned first. The database `hyvor_<component>` (plus `_testing` and `_e2e`) is created if it does not exist.

Then visit the component URL in your browser:

-   [https://hyvor.localhost](https://hyvor.localhost)
-   [https://talk.hyvor.localhost](https://talk.hyvor.localhost)
-   ...

Options:

```shell
# run another compose profile (default: dev), ex: E2E
./run core --e2e
./run core --profile e2e
```

### Worktrees

To work on multiple branches of a component at the same time, use git worktrees. Each worktree runs as its own instance, in parallel with the main one.

```shell
./wk add post post2          # create worktrees/post2 (new branch post2, or an existing one with ./wk add post post2 <branch>)
./run post post2             # https://post2.hyvor.localhost
```

```shell
./wk list post               # worktrees of post
./wk remove post post2       # remove one (refused if it has uncommitted changes)
./wk clean post              # remove all, with confirmation (refused if any has uncommitted changes)
```

-   The worktree name must start with the component name (`post2`, `post-new-editor`) and may only contain `a-z`, `0-9` and `-`.
-   `./run` exports these variables to the component's `compose.yaml`:

    | Variable                  | `./run post`           | `./run post post2`      |
    | ------------------------- | ---------------------- | ----------------------- |
    | `COMPONENT_INSTANCE`      | `post`                 | `post2`                 |
    | `COMPONENT_HOST`          | `post.hyvor.localhost` | `post2.hyvor.localhost` |
    | `COMPONENT_INTERNAL_HOST` | `post.hyvor.internal`  | `post2.hyvor.internal`  |
    | `COMPONENT_DB`            | `hyvor_post`           | `hyvor_post2`           |

    It also sets `COMPOSE_PROJECT_NAME` to the instance and `HYVOR_DEV_DIR` to the absolute path of this directory (use `${HYVOR_DEV_DIR}/internal` to mount `internal` from worktrees).
-   Components must use these variables for container names, Traefik routers, hosts, network aliases and database names. See [COMPONENT_CHANGES.md](COMPONENT_CHANGES.md) for the changes each component needs.
-   Services (Traefik, Postgres, Mailpit, SeaweedFS, Mercure) are shared by all instances.

### Stop

To stop all services, run:

```shell
docker compose down
```

To stop a specific component, run `CTRL+C` in the terminal where you ran the `./run` command.

### How it works

-   Code
    -   Each component has a Dockerfile that builds the development environment with all the required dependencies.
    -   They also have a `compose.yaml` file that sets up the containers, sometimes with additional services like Redis, etc.
    -   Everything runs in Docker containers, so you don't need to install anything on your local machine (except for basic requirements)
-   Domains
    -   Traefik listens to port 80 and 443 on your local machine.
    -   It routes requests to the correct service based on Docker labels using auto discovery.
    -   It uses the SSL certificates generated by `mkcert` to serve HTTPS.
    -   `mkcert` (usually) configures your OS and browser to trust the mkcert root certificate, so you don't see SSL warnings. A browser restart may be required.

### Adding a new component

1. Create the repository `hyvor/<component>`, with a `compose.yaml` that follows [COMPONENT_CHANGES.md](COMPONENT_CHANGES.md) (a `dev` profile, the `hyvor-network` network, `COMPONENT_*` variables).
2. Add it to `COMPONENTS` in `meta/sh/lib.sh`.
3. Add the directory to `.gitignore`.
4. Add it to the table above.

### PHPStorm Setup

-   CLI Interpreter.
    -   Go to Settings -> PHP, add new CLI interpreter.
    -   Select 'Docker, Vagrant, VM, Remote' -> Docker Compose, then the correct container
    -   Lifecycle -> Connect to existing container
-   Path mappings
    -   If the project uses bind mounts, it should be configured automatically.
    -   If not, add the path mappings manually to map from `<project>/backend` to /app/backend
-   PHPUnit
    -   Go to Settings -> PHP -> Test Frameworks
    -   Add new PHPUnit (PHPUnit by Remote Interpreter)
    -   Select the CLI interpreter you created earlier
    -   Set the composer autoload path
    -   Set default configuration path (usually `/app/backend/phpunit.dist.xml`)
-   PHPStan
    -   Go to Settings -> PHP -> Quality Tools -> PHPStan
    -   Enable PHPStan Inspection
    -   Set the interpreter
    -   Set the configuration path (usually `/app/backend/phpstan.dist.neon`)
    -   Go to Settings -> Editor -> Inspections -> PHP -> Quality Tools -> PHPStan
    -   Set Severity to 'Error'
