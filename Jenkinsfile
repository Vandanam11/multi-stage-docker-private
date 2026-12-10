
pipeline {
    agent any

    environment {
        DOCKER_IMAGE = "mvandana5440/docker-private"
        DOCKER_TAG   = "latest"

        AWS_REGION   = "ap-south-1"
        SECRET_NAME  = "dockerhub/credentials"
    }

    stages {

        // 1. Checkout GitHub
        stage('Git Checkout') {
            steps {
                checkout scm
            }
        }

        // 2. Build Docker Image
        stage('Build Docker Image') {
            steps {
                echo 'Building Multi-Stage Docker Image'

                sh '''
                    docker build -t ${DOCKER_IMAGE}:${DOCKER_TAG} .
                '''
            }
        }

        // 3. Test Docker Image
        stage('Test Docker Image') {
            steps {
                echo 'Testing Docker Image'

                sh '''
                    docker run --rm ${DOCKER_IMAGE}:${DOCKER_TAG}
                '''
            }
        }

        // 4. Docker Login using AWS Secrets Manager
        stage('Docker Login using AWS Secrets Manager') {
            steps {
                echo 'Retrieving Docker Hub credentials'

                sh '''
                    set +x
                    set -e

                    SECRET_JSON=$(aws secretsmanager get-secret-value \
                        --secret-id "$SECRET_NAME" \
                        --region "$AWS_REGION" \
                        --query SecretString \
                        --output text)

                    DOCKER_USER=$(echo "$SECRET_JSON" | jq -r '.username')
                    DOCKER_PASS=$(echo "$SECRET_JSON" | jq -r '.password')

                    if [ -z "$DOCKER_USER" ] || [ "$DOCKER_USER" = "null" ] ||
                       [ -z "$DOCKER_PASS" ] || [ "$DOCKER_PASS" = "null" ]; then
                        echo "ERROR: Docker credentials are missing"
                        exit 1
                    fi

                    echo "$DOCKER_PASS" | docker login \
                        --username "$DOCKER_USER" \
                        --password-stdin

                    echo "Docker Hub login successful"

                    unset SECRET_JSON DOCKER_USER DOCKER_PASS
                '''
            }
        }

        // 5. Push Docker Image
        stage('Push to Docker Hub') {
            steps {
                echo 'Pushing Docker Image'

                sh '''
                    docker push ${DOCKER_IMAGE}:${DOCKER_TAG}
                '''
            }
        }

        // 6. Deploy to Kubernetes
        stage('Deploy to Kubernetes') {
            steps {
                echo 'Deploying Docker Image to Kubernetes'

                sh '''
                    set -e

                    kubectl get nodes

                    kubectl get secret dockerhub-secret -n default

                    kubectl delete job docker-demo-job \
                        -n default --ignore-not-found=true --wait=true

                    kubectl apply -f docker-job.yaml

                    kubectl wait \
                        --for=condition=complete \
                        job/docker-demo-job \
                        -n default \
                        --timeout=120s

                    echo "Kubernetes Job completed successfully"

                    kubectl get pods -n default

                    kubectl logs job/docker-demo-job -n default
                '''
            }
        }

        // 7. Docker Cleanup
        stage('Docker Cleanup') {
            steps {
                echo 'Cleaning unused Docker resources'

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

        success {
            echo 'Docker image built, tested, pushed and deployed successfully!'
        }

        failure {
            echo 'Pipeline failed. Check Jenkins Console Output.'
        }
    }
}
