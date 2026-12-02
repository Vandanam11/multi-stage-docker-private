pipeline {
    agent any

    environment {
        DOCKER_IMAGE = "mvandana5440/docker-private"
        DOCKER_TAG   = "latest"

        AWS_REGION   = "ap-south-1"
        SECRET_NAME  = "dockerhub/credentials"
    }

    stages {

        // 1. Build Docker Image
        stage('Build Docker Image') {
            steps {
                echo 'Building Multi-Stage Docker Image'

                sh '''
                    docker build -t ${DOCKER_IMAGE}:${DOCKER_TAG} .
                '''
            }
        }

        // 2. Test Docker Image
        stage('Test Docker Image') {
            steps {
                echo 'Testing Docker Image'

                sh '''
                    docker run --rm ${DOCKER_IMAGE}:${DOCKER_TAG}
                '''
            }
        }

        // 3. Retrieve Credentials and Docker Login
        stage('Docker Login using AWS Secrets Manager') {
            steps {
                echo 'Retrieving Docker Hub credentials from AWS Secrets Manager'

                sh '''
                    set +x
                    set -e

                    # Retrieve secret from AWS Secrets Manager
                    SECRET_JSON=$(aws secretsmanager get-secret-value \
                        --secret-id "$SECRET_NAME" \
                        --region "$AWS_REGION" \
                        --query SecretString \
                        --output text)

                    # Extract username and password
                    DOCKER_USER=$(echo "$SECRET_JSON" | jq -r '.username')
                    DOCKER_PASS=$(echo "$SECRET_JSON" | jq -r '.password')

                    # Validate credentials
                    if [ -z "$DOCKER_USER" ] || [ "$DOCKER_USER" = "null" ] || \
                       [ -z "$DOCKER_PASS" ] || [ "$DOCKER_PASS" = "null" ]; then
                        echo "ERROR: Docker credentials are missing"
                        exit 1
                    fi

                    # Login to Docker Hub
                    echo "$DOCKER_PASS" | docker login \
                        --username "$DOCKER_USER" \
                        --password-stdin

                    echo "Docker Hub login successful"

                    # Remove temporary shell variables
                    unset SECRET_JSON DOCKER_USER DOCKER_PASS
                '''
            }
        }

        // 4. Push Docker Image
        stage('Push to Docker Hub') {
            steps {
                echo 'Pushing Docker Image to Docker Hub'

                sh '''
                    docker push ${DOCKER_IMAGE}:${DOCKER_TAG}
                '''
            }
        }

        // 5. Docker Cleanup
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

        success {
            echo 'Docker image successfully built, tested and pushed!'
        }

        failure {
            echo 'Pipeline failed. Please check the Jenkins console output.'
        }
    }
}
