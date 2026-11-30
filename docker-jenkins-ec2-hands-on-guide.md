# Docker + Jenkins CI/CD, Docker Hub, and EC2 Deployment

This guide documents the complete hands-on workflow for the multi-stage
Docker project.

## Project details

  ----------------------------------------------------------------------------------------------------
  Item                                Value
  ----------------------------------- ----------------------------------------------------------------
  GitHub repository                   `https://github.com/Vandanam11/multi-stage-docker-private.git`

  Docker Hub image                    `mvandana5440/docker-private:latest`

  Jenkins job                         `multi-stage-docker`

  Jenkins Docker Hub credential ID    `dockerhub-creds`

  Jenkins credential type             Username with password

  Docker Hub username                 `mvandana5440`

  EC2 project directory               `~/multi-stage-docker-private`
  ----------------------------------------------------------------------------------------------------

> Keep GitHub and Docker Hub access tokens private. Never put tokens,
> passwords, SSH private keys, or cloud credentials in the Git
> repository or Jenkinsfile.

------------------------------------------------------------------------

# Part 1: Prepare the project on EC2

## 1. Connect to your EC2 Ubuntu instance

SSH into the EC2 instance, then:

``` bash
cd ~/multi-stage-docker-private
pwd
ls -la
```

Confirm that the project contains your `Dockerfile` and `Jenkinsfile`.

## 2. Use this multi-stage Dockerfile

Open the file:

``` bash
nano Dockerfile
```

Use the following content:

``` dockerfile
# Stage 1: Builder
FROM ubuntu:latest AS builder

WORKDIR /app

# Create two files in the builder stage
RUN echo "Multistage build is successful" > message.txt
RUN echo "This file belongs only to builder stage" > builder-only.txt

# Stage 2: Final
FROM ubuntu:latest AS final

WORKDIR /app

# Copy only message.txt from the builder stage
COPY --from=builder /app/message.txt .

CMD ["cat", "message.txt"]
```

Save in Nano with `Ctrl + O`, press `Enter`, then `Ctrl + X`.

### Understand the Dockerfile

-   `FROM ubuntu:latest AS builder` creates the first stage and names it
    `builder`.
-   `WORKDIR /app` sets the working directory.
-   The two `RUN` instructions create files in the builder stage.
-   The second `FROM` starts a separate final stage.
-   `COPY --from=builder /app/message.txt .` copies only `message.txt`
    from the builder stage into the final stage.
-   `builder-only.txt` is not copied, so it is not present in the final
    image's filesystem.
-   `CMD` prints the contents of `message.txt` when the container
    starts.

This is a learning example of multi-stage builds. In a real application,
the builder stage might compile source code, and the final stage would
receive only the compiled artifact and the runtime dependencies it
needs.

## 3. Test the Dockerfile locally on EC2

Build the image:

``` bash
sudo docker build -t mvandana5440/docker-private:latest .
```

Run it:

``` bash
sudo docker run --rm mvandana5440/docker-private:latest
```

Expected output:

``` text
Multistage build is successful
```

Check the final image filesystem:

``` bash
sudo docker run --rm -it --entrypoint /bin/bash mvandana5440/docker-private:latest
```

Inside the container:

``` bash
ls -l
cat message.txt
cat builder-only.txt
```

Expected: - `message.txt` exists and contains the success message. -
`builder-only.txt` returns `No such file or directory`.

Exit the container:

``` bash
exit
```

------------------------------------------------------------------------

# Part 2: Push the project to GitHub

## 4. Check Git configuration and repository

From the project directory:

``` bash
git status
git remote -v
git branch
```

The remote should point to:

``` text
https://github.com/Vandanam11/multi-stage-docker-private.git
```

If `origin` already exists but points to a different URL:

``` bash
git remote set-url origin https://github.com/Vandanam11/multi-stage-docker-private.git
```

If no `origin` remote exists:

``` bash
git remote add origin https://github.com/Vandanam11/multi-stage-docker-private.git
```

Verify:

``` bash
git remote -v
```

## 5. Commit and push the changes

Before adding files, inspect the status and make sure no secrets or
private keys are included.

``` bash
git status
git add Dockerfile Jenkinsfile
git status
git commit -m "Add multi-stage Docker build and Jenkins pipeline"
git branch -M main
git push -u origin main
```

If Git asks for HTTPS authentication, use a GitHub Personal Access Token
where required, not your GitHub account password.

------------------------------------------------------------------------

# Part 3: Configure Docker access for Jenkins

The Jenkins pipeline runs Docker commands as the Linux `jenkins` user.
That user needs permission to access the Docker daemon socket.

## 6. Check Docker service and socket

On the EC2 instance:

``` bash
sudo systemctl status docker
ls -l /var/run/docker.sock
```

A typical socket permission looks like:

``` text
srw-rw---- 1 root docker ... /var/run/docker.sock
```

This indicates that the `docker` group can access the Docker socket.

## 7. Add Jenkins to the Docker group

``` bash
sudo usermod -aG docker jenkins
```

Restart Jenkins so its process receives the updated group membership:

``` bash
sudo systemctl restart jenkins
```

Check the user's groups:

``` bash
groups jenkins
```

The output should include `docker`.

Test Docker access as Jenkins:

``` bash
sudo -u jenkins -H docker ps
```

This should run without a Docker socket permission error.

> **Security note:** Membership in the Docker group effectively grants
> root-level control of the host. Only add trusted users to this group.
> Do not solve this problem by making `/var/run/docker.sock`
> world-writable with `chmod 666`.

If the command still fails, check the Docker service, socket ownership,
Jenkins service status, and group membership before rerunning the
pipeline.

------------------------------------------------------------------------

# Part 4: Add Docker Hub credentials in Jenkins

## 8. Create a Docker Hub access token

1.  Sign in to Docker Hub as `mvandana5440`.
2.  Open Account Settings and find Personal access tokens.
3.  Create a token with the permissions needed to push to the
    repository. Read and Write access is appropriate for this
    build-and-push pipeline.
4.  Copy the token and store it securely. You may not be able to view it
    again.

## 9. Add the credentials to Jenkins

In Jenkins:

1.  Open **Manage Jenkins → Credentials**.
2.  Open the appropriate domain, usually **System → Global credentials
    (unrestricted)**.
3.  Select **Add Credentials**.
4.  Enter:

  Field         Value
  ------------- ------------------------------
  Kind          Username with password
  Scope         Global
  Username      `mvandana5440`
  Password      Your Docker Hub access token
  ID            `dockerhub-creds`
  Description   Docker Hub credentials

5.  Save.

The ID must match the `credentialsId` used in the Jenkinsfile exactly.

------------------------------------------------------------------------

# Part 5: Create or configure the Jenkins pipeline

## 10. Create a Pipeline job

If you have not already created the job:

1.  Open Jenkins Dashboard.

2.  Select **New Item**.

3.  Enter `multi-stage-docker`.

4.  Select **Pipeline** and click OK.

5.  Under Pipeline, choose **Pipeline script from SCM**.

6.  Set SCM to **Git**.

7.  Repository URL:

    ``` text
    https://github.com/Vandanam11/multi-stage-docker-private.git
    ```

8.  Set the branch to `*/main`.

9.  Set Script Path to `Jenkinsfile`.

10. Save.

If the GitHub repository is private, configure a Jenkins Git credential
that has permission to read it. This Git credential is separate from the
Docker Hub credential.

## 11. Use this Jenkinsfile

The pipeline builds the image, runs a basic container smoke test, logs
in to Docker Hub using Jenkins credentials, pushes the image, and cleans
up dangling images and unused build cache.

``` groovy
pipeline {
    agent any

    environment {
        DOCKER_IMAGE = "mvandana5440/docker-private"
        DOCKER_TAG = "latest"
    }

    stages {

        stage('Build Docker Image') {
            steps {
                echo 'Building Multi-Stage Docker Image'

                sh '''
                    docker build -t ${DOCKER_IMAGE}:${DOCKER_TAG} .
                '''
            }
        }

        stage('Test Docker Image') {
            steps {
                echo 'Testing Docker Image'

                sh '''
                    docker run --rm ${DOCKER_IMAGE}:${DOCKER_TAG}
                '''
            }
        }

        stage('Docker Login') {
            steps {
                withCredentials([usernamePassword(
                    credentialsId: 'dockerhub-creds',
                    usernameVariable: 'DOCKER_USER',
                    passwordVariable: 'DOCKER_PASS'
                )]) {
                    sh '''
                        set +x
                        echo "$DOCKER_PASS" | docker login \
                            -u "$DOCKER_USER" --password-stdin
                    '''
                }
            }
        }

        stage('Push to Docker Hub') {
            steps {
                sh '''
                    docker push ${DOCKER_IMAGE}:${DOCKER_TAG}
                '''
            }
        }

        stage('Docker Cleanup') {
            steps {
                echo 'Cleaning unused Docker images and build cache'

                sh '''
                    docker image prune -f
                    docker builder prune -f
                '''
            }
        }
    }

    post {
        always {
            sh 'docker logout || true'
            echo 'Pipeline completed'
        }
    }
}
```

### What each stage does

  -----------------------------------------------------------------------
  Stage                               Purpose
  ----------------------------------- -----------------------------------
  Build Docker Image                  Builds the image from the
                                      Dockerfile in the Jenkins workspace

  Test Docker Image                   Runs the image and checks that the
                                      command completes successfully

  Docker Login                        Authenticates to Docker Hub using
                                      Jenkins credentials

  Push to Docker Hub                  Uploads the tagged image to Docker
                                      Hub

  Docker Cleanup                      Removes dangling images and unused
                                      build cache

  Post                                Attempts to log out after the
                                      pipeline
  -----------------------------------------------------------------------

The test stage is a basic smoke test: for this example, it checks that
the container can run `cat message.txt` and exit successfully.

**Cleanup note:** The cleanup stage runs only if the pipeline reaches
it. The commands shown remove dangling images and unused build cache,
not every image on the host. On a shared Jenkins agent, coordinate
cleanup with other jobs because they may rely on cached layers.

## 12. Run the Jenkins pipeline

1.  Open the `multi-stage-docker` job.
2.  Select **Build Now**.
3.  Open **Console Output**.
4.  Check that all stages complete successfully.

The image being pushed is:

``` text
mvandana5440/docker-private:latest
```

If the build fails with:

``` text
permission denied while trying to connect to the Docker API
```

return to Part 3 and verify:

``` bash
groups jenkins
ls -l /var/run/docker.sock
sudo -u jenkins -H docker ps
```

Do not change the Jenkinsfile to work around a Docker socket permission
problem.

------------------------------------------------------------------------

# Part 6: Pull the private Docker Hub image onto EC2

After Jenkins successfully pushes the image, pull it onto the EC2
instance.

## 13. Log in to Docker Hub from EC2

Use your Docker Hub access token when prompted:

``` bash
sudo docker login -u mvandana5440
```

Enter the access token at the password prompt. Do not put the token
directly in the command or save it in your Git repository.

Expected:

``` text
Login Succeeded
```

## 14. Pull the image

``` bash
sudo docker pull mvandana5440/docker-private:latest
```

Verify that it is present:

``` bash
sudo docker images
```

You should see `mvandana5440/docker-private` with the `latest` tag.

------------------------------------------------------------------------

# Part 7: Run the image on EC2 in two ways

This image runs a command that prints a message and then exits. It is
not a web server, so port mapping is not required.

## Method 1: Run in the foreground

First, check whether a container with the chosen name already exists:

``` bash
sudo docker ps -a
```

If an old container named `docker-private-container` exists, remove it
if you no longer need it:

``` bash
sudo docker rm -f docker-private-container
```

Run the image:

``` bash
sudo docker run --name docker-private-container mvandana5440/docker-private:latest
```

Expected output:

``` text
Multistage build is successful
```

The command returns to your EC2 shell after the container exits.

Check its status:

``` bash
sudo docker ps -a
```

Expected status:

``` text
Exited (0)
```

`Exited (0)` is expected here. The container successfully ran
`cat message.txt`, printed the message, and finished.

View the output again:

``` bash
sudo docker logs docker-private-container
```

Remove the stopped container when finished:

``` bash
sudo docker rm docker-private-container
```

### Foreground run with automatic removal

For a quick test without keeping a stopped container:

``` bash
sudo docker run --rm mvandana5440/docker-private:latest
```

`--rm` automatically removes the container after it exits.

## Method 2: Run in detached mode

Detached mode starts the container in the background and immediately
returns control to your terminal.

If a container with this name already exists, remove it first if it is
no longer needed:

``` bash
sudo docker rm -f docker-private-container
```

Start the container:

``` bash
sudo docker run -d --name docker-private-container mvandana5440/docker-private:latest
```

Check all containers:

``` bash
sudo docker ps -a
```

For this particular Dockerfile, the container will usually show
`Exited (0)` very quickly. This is normal: detached mode does not keep a
container alive after its main process has completed.

View its output:

``` bash
sudo docker logs docker-private-container
```

Expected output:

``` text
Multistage build is successful
```

Remove it when finished:

``` bash
sudo docker rm docker-private-container
```

> **Important:** `-d` means detached/background mode; it does not mean
> "keep the container running forever." A container runs only while its
> main process is running. To keep a service container running, its
> application must be a long-running process, such as a web server.

------------------------------------------------------------------------

# Part 8: Useful Docker commands

  -------------------------------------------------------------------------------------------
  Task                                Command
  ----------------------------------- -------------------------------------------------------
  List running containers             `sudo docker ps`

  List all containers                 `sudo docker ps -a`

  List local images                   `sudo docker images`

  Pull an image                       `sudo docker pull mvandana5440/docker-private:latest`

  View container logs                 `sudo docker logs docker-private-container`

  Inspect a container                 `sudo docker inspect docker-private-container`

  Stop a running container            `sudo docker stop docker-private-container`

  Remove a container                  `sudo docker rm docker-private-container`

  Remove a container even if running  `sudo docker rm -f docker-private-container`

  Remove an image                     `sudo docker rmi mvandana5440/docker-private:latest`

  Log out of Docker Hub               `sudo docker logout`
  -------------------------------------------------------------------------------------------

------------------------------------------------------------------------

# Part 9: End-to-end workflow recap

``` text
EC2 Ubuntu project directory
        |
        v
Update Dockerfile and Jenkinsfile
        |
        v
Git add, commit and push
        |
        v
GitHub repository
Vandanam11/multi-stage-docker-private
        |
        v
Jenkins checks out the repository
        |
        v
Build Docker image
        |
        v
Test Docker image
        |
        v
Docker Hub login using Jenkins credentials
        |
        v
Push image to Docker Hub
        |
        v
Docker Hub private image
mvandana5440/docker-private:latest
        |
        v
EC2 authenticates to Docker Hub
        |
        v
EC2 pulls the private image
        |
        v
Run container in foreground or detached mode
        |
        v
Check output and container status
```

## Final verification checklist

-   [ ] Dockerfile builds successfully on EC2.
-   [ ] `message.txt` is present in the final image.
-   [ ] `builder-only.txt` is absent from the final image.
-   [ ] Git changes are pushed to the GitHub repository.
-   [ ] Jenkins user can run Docker commands.
-   [ ] Jenkins Docker Hub credential ID is `dockerhub-creds`.
-   [ ] Jenkins checks out the latest `main` branch.
-   [ ] Jenkins builds and tests the Docker image.
-   [ ] Jenkins pushes `mvandana5440/docker-private:latest`.
-   [ ] EC2 successfully logs in to Docker Hub.
-   [ ] EC2 successfully pulls the private image.
-   [ ] Foreground run prints the expected message.
-   [ ] Detached run is checked with `docker ps -a` and its logs.

## Key concepts to remember for interviews

1.  **Docker image vs container:** An image is a packaged template; a
    container is a running or stopped instance created from that image.
2.  **Multi-stage build:** Separates build-time operations from the
    final runtime image.
3.  **`COPY --from=builder`:** Copies only the paths you specify from an
    earlier stage.
4.  **Jenkins credentials:** Stores sensitive authentication details
    outside the Jenkinsfile.
5.  **Docker socket:** Allows authorized local processes to communicate
    with the Docker daemon.
6.  **`docker pull`:** Downloads an image from a registry.
7.  **`docker run`:** Creates and starts a container from an image.
8.  **`-d`:** Runs the container in detached mode.
9.  **`--rm`:** Removes the container automatically after it exits.
10. **`Exited (0)`:** The container's main process completed
    successfully.

------------------------------------------------------------------------

**Project repositories**

-   GitHub: https://github.com/Vandanam11/multi-stage-docker-private
-   Docker Hub image: `mvandana5440/docker-private:latest`
