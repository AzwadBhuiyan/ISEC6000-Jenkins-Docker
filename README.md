# Jenkins in Docker, set up for safer builds

[![Verify](https://github.com/AzwadBhuiyan/ISEC6000-Jenkins-Docker/actions/workflows/verify.yml/badge.svg)](https://github.com/AzwadBhuiyan/ISEC6000-Jenkins-Docker/actions/workflows/verify.yml)

A Jenkins server that builds and tests containers without being handed control of the computer it runs on. One command starts it. I made it for the unit ISEC6000 at Curtin University, together with the [pipeline that runs on it](https://github.com/AzwadBhuiyan/aws-elastic-beanstalk-express-js-sample).

## The problem it solves

A Jenkins container needs a Docker engine to build images. The usual shortcut is to share the host's Docker socket (`/var/run/docker.sock`) with it. Whoever controls that socket controls the host, so one bad plugin or build script is enough to take over the machine.

Here, Jenkins gets its own Docker engine in a second container instead, and has to prove who it is before it may use it.

```mermaid
flowchart LR
    you[Your browser] -->|127.0.0.1:8080 only| jenkins
    subgraph net[Private Docker network]
        jenkins[Jenkins<br/>normal user, uid 1000] -->|port 2376, both sides<br/>show a certificate| dind[Separate Docker engine]
        dind --> builds[Build containers]
    end
```

## What is protected, and how it is checked

[`verify.sh`](verify.sh) tests these settings on the running system. GitHub runs it on every push.

| Setting | Why |
|---|---|
| The host's Docker socket is not shared | A build cannot start or change containers on the host |
| Jenkins runs as uid 1000, not root, and is not privileged | A break-in through a plugin starts with fewer rights |
| Mutual TLS between Jenkins and the Docker engine | A client without a certificate is refused. The test tries it |
| Certificates are mounted read-only | Jenkins can use them but not replace them |
| The web page is published on `127.0.0.1` only | Other computers cannot reach the login page |
| The Docker API is not published at all | It exists only inside the private network |

A second job goes further: it installs the plugins, gives this Jenkins the [real pipeline](https://github.com/AzwadBhuiyan/aws-elastic-beanstalk-express-js-sample/blob/main/Jenkinsfile), and waits until it has tested, scanned and built the app.

## Start it

You need Docker Engine 24 or later with Compose.

```bash
git clone https://github.com/AzwadBhuiyan/ISEC6000-Jenkins-Docker.git
cd ISEC6000-Jenkins-Docker
docker compose up -d --build --wait
bash verify.sh
```

Open <http://127.0.0.1:8080>. The first login asks for this password:

```bash
docker exec jenkins-controller cat /var/jenkins_home/secrets/initialAdminPassword
```

**To run the pipeline:** install the plugins *Pipeline*, *Docker Pipeline*, *Git* and *Workspace Cleanup*. Create a Pipeline job that reads the `Jenkinsfile` from the app's repository. To publish the image, add your Docker Hub login as a credential with the ID `docker-hub-credentials`.

Stop with `docker compose down`. Add `-v` to delete the stored jobs and certificates as well.

## Limits

I first described this setup as fully isolated from the host. That was too strong, and these are the trade-offs:

- **Docker-in-Docker needs a privileged container.** The host's socket is out of reach, but a build that breaks out of the inner engine is in a container with [full access to the host](https://hub.docker.com/_/docker). For builds you do not trust, use a separate virtual machine or a rootless builder.
- **Builds run on the Jenkins controller itself.** Fine for one person. A team should add separate build agents.
- **The Docker engine can read the Jenkins home folder,** because both need the workspace. Stored credentials are encrypted, but the key is in the same folder.
- **Traffic to the web page is plain HTTP.** That is acceptable on `127.0.0.1`. Anywhere else, put a reverse proxy with TLS in front.

## Files

| File | Job |
|---|---|
| `Dockerfile` | Jenkins LTS on Java 21, plus the Docker command line client |
| `docker-compose.yml` | Both containers, the private network, volumes and health checks |
| `verify.sh` | 11 checks of the security settings |
| `tests/` | Runs the real pipeline end to end, without publishing |

## Updated in December 2026

- Java 17 to Java 21, because new Jenkins releases no longer support 17.
- Health checks, so that Jenkins starts only when its Docker engine is ready.
- Closed port 50000. It is for remote build agents, and there are none.
- The automated checks above.
