pipeline {
    agent any

    environment {
        NEXUS_URL        = "localhost:8083"
        IMAGE_NAME       = "employee-app"
        NEXUS_CREDENTIAL = "nexus-credentials"
        K8S_DEV_NS       = "dev"
        K8S_PROD_NS      = "prod"
    }

    tools {
        maven "Maven3"
    }

    stages {

        stage('Checkout') {
            steps {
                echo "========== STAGE: Checkout =========="
                echo "Branch: ${GIT_BRANCH}"
                checkout scm
            }
        }

        stage('Build') {
            steps {
                echo "========== STAGE: Build =========="
                sh 'mvn clean package -DskipTests'
                echo "Build SUCCESS"
            }
        }

        stage('Test') {
            steps {
                echo "========== STAGE: Test =========="
                sh 'mvn test'
            }
            post {
                always {
                    junit allowEmptyResults: true,
                          testResults: '**/target/surefire-reports/*.xml'
                }
            }
        }

        stage('Docker Build') {
            when {
                anyOf {
                    branch 'main'
                    branch 'dev'
                }
            }
            steps {
                echo "========== STAGE: Docker Build =========="
                script {
                    def imageTag = "${env.NEXUS_URL}/${env.IMAGE_NAME}:${GIT_BRANCH}-${BUILD_NUMBER}"
                    def latestTag = "${env.NEXUS_URL}/${env.IMAGE_NAME}:${GIT_BRANCH}-latest"

                    sh "docker build -t ${imageTag} -t ${latestTag} ."
                    echo "Docker image built: ${imageTag}"
                    
                    env.IMAGE_TAG   = imageTag
                    env.LATEST_TAG  = latestTag
                }
            }
        }

        stage('Push to Nexus') {
            when {
                anyOf {
                    branch 'main'
                    branch 'dev'
                }
            }
            steps {
                echo "========== STAGE: Push to Nexus =========="
                script {
                    withCredentials([usernamePassword(
                        credentialsId: env.NEXUS_CREDENTIAL,
                        usernameVariable: 'NEXUS_USER',
                        passwordVariable: 'NEXUS_PASS'
                    )]) {
                        sh "echo ${NEXUS_PASS} | docker login ${env.NEXUS_URL} -u ${NEXUS_USER} --password-stdin"
                        sh "docker push ${env.IMAGE_TAG}"
                        sh "docker push ${env.LATEST_TAG}"
                        echo "Image pushed to Nexus: ${env.IMAGE_TAG}"
                    }
                }
            }
        }

        stage('Deploy to Dev') {
            when {
                branch 'dev'
            }
            steps {
                echo "========== STAGE: Deploy to DEV Kubernetes =========="
                script {
                    sh "kubectl apply -f k8s/dev/namespace.yaml"
                    sh "kubectl apply -f k8s/dev/secret.yaml"
                    sh "kubectl apply -f k8s/dev/configmap.yaml"
                    sh "kubectl apply -f k8s/dev/postgres.yaml"
                    sh "kubectl apply -f k8s/dev/deployment.yaml"
                    sh "kubectl apply -f k8s/dev/service.yaml"

                    sh """
                        kubectl set image deployment/employee-app \
                        employee-app=${env.IMAGE_TAG} \
                        -n ${env.K8S_DEV_NS}
                    """

                    sh """
                        kubectl rollout status deployment/employee-app \
                        -n ${env.K8S_DEV_NS} \
                        --timeout=180s
                    """
                    echo "Deployed to DEV namespace successfully!"
                }
            }
        }

        stage('Deploy to Prod') {
            when {
                branch 'main'
            }
            steps {
                echo "========== STAGE: Deploy to PROD Kubernetes =========="
                script {
                    sh "kubectl apply -f k8s/prod/namespace.yaml"
                    sh "kubectl apply -f k8s/prod/secret.yaml"
                    sh "kubectl apply -f k8s/prod/configmap.yaml"
                    sh "kubectl apply -f k8s/prod/postgres.yaml"
                    sh "kubectl apply -f k8s/prod/deployment.yaml"
                    sh "kubectl apply -f k8s/prod/service.yaml"

                    sh """
                        kubectl set image deployment/employee-app \
                        employee-app=${env.IMAGE_TAG} \
                        -n ${env.K8S_PROD_NS}
                    """

                    sh """
                        kubectl rollout status deployment/employee-app \
                        -n ${env.K8S_PROD_NS} \
                        --timeout=180s
                    """
                    echo "Deployed to PROD namespace successfully!"
                }
            }
        }

    }

    post {
        success {
            echo "=========================================="
            echo " PIPELINE SUCCESS - Branch: ${GIT_BRANCH}"
            echo "=========================================="
        }
        failure {
            echo "=========================================="
            echo " PIPELINE FAILED - Branch: ${GIT_BRANCH}"
            echo "=========================================="
        }
        always {
            sh "docker logout ${env.NEXUS_URL} || true"
            cleanWs()
        }
    }
}
