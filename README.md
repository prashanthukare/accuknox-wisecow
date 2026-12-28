# Wisecow on Kubernetes

Practical assessment submission for the AccuKnox DevOps Trainee role.

**No hosted demo.** This app runs on your own machine or your own cluster, so
there is no public link to click. The one command that proves it:

```bash
docker build -t wisecow:local . && docker run --rm -p 4499:4499 wisecow:local
```

Then open <http://localhost:4499>. Screenshots of each proof point are listed
under [Proof it runs](#proof-it-runs).

Wisecow is a tiny web server that answers every request with a random fortune
rendered by `cowsay`. This repo takes that app, packages it in a Docker image,
deploys it on Kubernetes behind a Service and an HTTPS Ingress with a
self-signed certificate, and builds and pushes the image with GitHub Actions on
every commit.

The Wisecow application (`wisecow.sh`) is from
[nyrahul/wisecow](https://github.com/nyrahul/wisecow) and stays under its
Apache 2.0 licence (see `LICENSE`). The Dockerfile, the Kubernetes manifests,
the GitHub Actions workflow and the scripts in `scripts/` are my own work.

## Repository layout

| Path | What it is |
|---|---|
| `wisecow.sh` | The application. A bash script that listens on port 4499 and answers every request with a fortune from `cowsay`. |
| `Dockerfile` | Builds an Ubuntu image with `cowsay`, `fortune-mod` and `netcat` installed, and runs `wisecow.sh`. |
| `k8s/deployment.yaml` | Runs 2 pods of the app with TCP readiness and liveness probes and CPU/memory limits. |
| `k8s/service.yaml` | A ClusterIP Service that gives the pods one stable address on port 4499. |
| `k8s/ingress.yaml` | An nginx Ingress that serves the app at `https://wisecow.local` with the TLS secret `wisecow-tls`. |
| `.github/workflows/build-push.yaml` | On every push to `main`: build the image, push `latest` and the commit SHA to Docker Hub, then (when a kubeconfig secret is set) roll it out to Kubernetes. |
| `scripts/system_health_monitor.sh` | CPU, memory, disk and top processes, with an alert when a threshold is crossed. |
| `scripts/app_health_checker.sh` | Calls a URL and decides up or down from the HTTP status code. |
| `scripts/README.md` | Usage and sample output for both scripts. |

## Run the app locally, without Docker

```bash
sudo apt install fortune-mod cowsay netcat-openbsd -y
./wisecow.sh
```

Then open <http://localhost:4499>.

## Build and run the Docker image

```bash
docker build -t wisecow:local .
docker run --rm -p 4499:4499 wisecow:local
```

Then open <http://localhost:4499>.

The Dockerfile installs `cowsay` and `fortune` into `/usr/games`, which is why
it adds that folder to `PATH`. Without that line the script exits with
"Install prerequisites" even though the packages are there.

## Deploy on Kubernetes

The steps below use minikube because it runs on one laptop. Any cluster works
the same way, and the manifests do not depend on minikube.

### 1. Start a cluster

```bash
minikube start
kubectl get nodes
```

### 2. Install an ingress controller

The Ingress needs a controller to answer on port 443. This is a **step for
you**, because it depends on your cluster:

```bash
# minikube
minikube addons enable ingress
kubectl get pods -n ingress-nginx

# any other cluster
helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx
helm install ingress-nginx ingress-nginx/ingress-nginx \
  --namespace ingress-nginx --create-namespace
```

Wait until the controller pod shows `Running` before going on.

### 3. Create the Docker Hub image pull path

The Deployment pulls `prashanthukare/wisecow:latest`. That image is built by the
workflow in this repo (see the next section), so the first build has to happen
before the pods can start.

### 4. Deploy

```bash
kubectl apply -f k8s/
kubectl get pods
kubectl get svc wisecow
kubectl get ingress wisecow
```

Two pods should come up. To check the app before touching TLS:

```bash
kubectl port-forward svc/wisecow 4499:4499
curl -s http://localhost:4499
```

### 5. Enable TLS with a self-signed certificate (local cluster, challenge goal)

The certificate is created on your machine with `openssl` and stored in the
cluster as a TLS secret. The Ingress already points at a secret called
`wisecow-tls`, so the name has to match.

```bash
# 1. create the key and the certificate
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout tls.key -out tls.crt \
  -subj "/CN=wisecow.local" \
  -addext "subjectAltName=DNS:wisecow.local"

# 2. load it into Kubernetes as the secret the Ingress expects
kubectl create secret tls wisecow-tls --key tls.key --cert tls.crt

# 3. point wisecow.local at the cluster (minikube example)
sudo sh -c "echo \"$(minikube ip) wisecow.local\" >> /etc/hosts"

# 4. test it
curl -k https://wisecow.local
```

`wisecow.local` is a name that only exists on your own machine, because you add
it to `/etc/hosts` yourself. It is not a public address, and nothing outside
your cluster can open it.

`-k` is needed in the last command only because the certificate is self-signed,
so no machine trusts it yet. A browser will show a warning for the same reason,
and that is expected. On a real domain you would use cert-manager or a
certificate from a real authority instead of `openssl`.

Do not commit `tls.key` or `tls.crt`. They are already listed in
`.dockerignore`, and they belong in the cluster secret, not in git.

### 6. GitHub Actions: build and push on every commit

The workflow is `.github/workflows/build-push.yaml`. It runs on every push to
`main`, builds the image and pushes two tags to Docker Hub:
`latest` and the full commit SHA.

It needs two repository secrets. Until they exist the workflow still runs green
and simply skips the build, so a fresh clone is not red on the first push.
**This part is for you**, because the token is yours and should never be in the
repo or in chat:

1. On Docker Hub: **Account settings → Security → New access token**. Give it
   read/write access and copy the token once (Docker Hub will not show it
   again).
2. On GitHub: **repo → Settings → Secrets and variables → Actions → New
   repository secret**:
   - `DOCKERHUB_USERNAME` = your Docker Hub username (`prashanthukare`)
   - `DOCKERHUB_TOKEN` = the access token from step 1
3. Push a commit, then open the **Actions** tab and watch the
   "Build and push image" run. The image appears on Docker Hub as
   `prashanthukare/wisecow`.

### 7. Automatic deployment to Kubernetes (challenge goal)

The workflow has a second job, `deploy`. It applies the manifests and runs
`kubectl set image` with the commit SHA tag, so the cluster always runs exactly
the image that was just built.

It only runs when the repository secret `KUBE_CONFIG` exists, because a
workflow cannot reach a cluster without credentials. Without that secret the
workflow still succeeds and skips the deploy step.

**This part is for you:**

```bash
# take your kubeconfig, base64 it and paste the output as the secret value
base64 -w0 ~/.kube/config
```

Then add it on GitHub as the secret `KUBE_CONFIG`.

Two things to keep in mind: the kubeconfig has to point at a cluster the
internet can reach, so a local minikube on a laptop will not work from GitHub's
runners (a cloud cluster, or minikube tunnel with a public address, does), and
that secret gives the workflow admin rights on the cluster, so use a test
cluster.

## Scripts

Both are plain bash, need no dependencies beyond `curl`, `ps` and `df`, and are
documented with sample output in [`scripts/README.md`](scripts/README.md).

```bash
# CPU, memory, disk, top processes; exits 1 when something is over a threshold
./scripts/system_health_monitor.sh

# is the app up? exits 0 when the status code matches
./scripts/app_health_checker.sh http://localhost:4499
CURL_OPTS=-k ./scripts/app_health_checker.sh https://wisecow.local
```

## Proof it runs

I have not committed screenshots yet. These are the five captures that prove the
setup end to end, each with the command that produces it. Save them in a `docs/`
folder and replace this list with the images once they exist.

1. **The build finishes.** Run `docker build -t wisecow:local .` and capture the
   last line, `Successfully tagged wisecow:local` (or the BuildKit line
   `naming to docker.io/library/wisecow:local`).
2. **The container runs.** Run `docker run --rm -p 4499:4499 wisecow:local` and
   capture `Wisdom served on port=4499...` in the terminal.
3. **The app answers.** Capture `curl http://localhost:4499`, or the browser on
   <http://localhost:4499>, showing the cow and a fortune.
4. **The pods are running.** Capture `kubectl get pods` with two `wisecow-...`
   pods `Running` and `1/1` ready, plus `kubectl get ingress wisecow` showing the
   host and port 443.
5. **TLS works.** Capture the browser on `https://wisecow.local` with the padlock
   after accepting the self-signed certificate, or `curl -k -v
   https://wisecow.local` showing the certificate lines and `HTTP/1.1 200`.

Suggested file names: `docs/1-build.png`, `docs/2-container.png`,
`docs/3-browser.png`, `docs/4-pods.png`, `docs/5-tls.png`.

## How the pieces fit together

1. A commit lands on `main`.
2. GitHub Actions builds the Docker image and pushes it to Docker Hub with the
   commit SHA as one of the tags.
3. The deploy job (when `KUBE_CONFIG` is set) applies the manifests and updates
   the Deployment to that SHA.
4. The Deployment keeps 2 pods behind the `wisecow` Service.
5. The Ingress terminates TLS with the `wisecow-tls` secret and forwards to the
   Service on port 4499.
