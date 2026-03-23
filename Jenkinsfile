pipeline {
    agent any

    parameters {
        choice(
            name: 'ENVIRONMENT',
            choices: ['dev', 'test', 'prod'],
            description: 'Select deployment environment'
        )
    }

    environment {
        NEXUS_URL        = "localhost:8083"
        IMAGE_NAME       = "employee-app"
        NEXUS_CREDENTIAL = "nexus-credentials"
        SONAR_PROJECT    = "employee-app"
        K8S_DEV_NS       = "dev"
        K8S_TEST_NS      = "test"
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
                echo "Environment selected: ${params.ENVIRONMENT}"
                checkout scm
            }
        }

        stage('SAST - SonarQube') {
            steps {
                echo "========== STAGE: SAST - SonarQube =========="
                withSonarQubeEnv('SonarQube') {
                    sh """
                        mvn sonar:sonar \
                        -Dsonar.projectKey=${env.SONAR_PROJECT} \
                        -Dsonar.projectName=${env.SONAR_PROJECT} \
                        -Dsonar.java.binaries=target/classes
                    """
                }
                echo "SonarQube scan completed!"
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

        stage('SCA - OWASP Dependency Check') {
            steps {
                echo "========== STAGE: SCA - OWASP Dependency Check =========="
                sh """
                    docker run --rm \
                    -v \$(pwd):/src \
                    -v \$(pwd)/owasp-report:/report \
                    owasp/dependency-check:latest \
                    --scan /src \
                    --format HTML \
                    --out /report \
                    --project employee-app \
                    --nvdApiKey no-key \
                    --disableAssembly \
                    || true
                """
                echo "OWASP Dependency Check completed!"
            }
        }

        stage('Docker Build') {
            steps {
                echo "========== STAGE: Docker Build =========="
                script {
                    def imageTag  = "${env.NEXUS_URL}/${env.IMAGE_NAME}:${params.ENVIRONMENT}-${BUILD_NUMBER}"
                    def latestTag = "${env.NEXUS_URL}/${env.IMAGE_NAME}:${params.ENVIRONMENT}-latest"

                    sh "docker build -t ${imageTag} -t ${latestTag} ."
                    echo "Docker image built: ${imageTag}"

                    env.IMAGE_TAG  = imageTag
                    env.LATEST_TAG = latestTag
                }
            }
        }

        stage('Image Scan - Trivy') {
            steps {
                echo "========== STAGE: Image Scan - Trivy =========="
                sh """
                    docker run --rm \
                    -v /var/run/docker.sock:/var/run/docker.sock \
                    aquasec/trivy:latest image \
                    --exit-code 0 \
                    --severity HIGH,CRITICAL \
                    --format table \
                    ${env.IMAGE_TAG}
                """
                echo "Trivy image scan completed!"
            }
        }

        stage('Push to Nexus') {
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

        stage('Deploy to Kubernetes') {
            steps {
                echo "========== STAGE: Deploy to ${params.ENVIRONMENT} =========="
                script {
                    def ns = ""
                    def k8sDir = ""

                    if (params.ENVIRONMENT == 'dev') {
                        ns     = "${env.K8S_DEV_NS}"
                        k8sDir = "k8s/dev"
                    } else if (params.ENVIRONMENT == 'test') {
                        ns     = "${env.K8S_TEST_NS}"
                        k8sDir = "k8s/test"
                    } else if (params.ENVIRONMENT == 'prod') {
                        ns     = "${env.K8S_PROD_NS}"
                        k8sDir = "k8s/prod"
                    }

                    sh "kubectl apply -f ${k8sDir}/namespace.yaml"
                    sh "kubectl apply -f ${k8sDir}/secret.yaml"
                    sh "kubectl apply -f ${k8sDir}/configmap.yaml"
                    sh "kubectl apply -f ${k8sDir}/postgres.yaml"
                    sh "kubectl apply -f ${k8sDir}/deployment.yaml"
                    sh "kubectl apply -f ${k8sDir}/service.yaml"

                    sh """
                        kubectl set image deployment/employee-app \
                        employee-app=${env.IMAGE_TAG} \
                        -n ${ns}
                    """

                    sh """
                        kubectl rollout status deployment/employee-app \
                        -n ${ns} \
                        --timeout=180s
                    """
                    echo "Deployed to ${params.ENVIRONMENT} successfully!"
                }
            }
        }

    }

    post {
        success {
            echo "=========================================="
            echo " PIPELINE SUCCESS - ENV: ${params.ENVIRONMENT}"
            echo "=========================================="
        }
        failure {
            echo "=========================================="
            echo " PIPELINE FAILED - ENV: ${params.ENVIRONMENT}"
            echo "=========================================="
        }
        always {
            sh "docker logout ${env.NEXUS_URL} || true"
            cleanWs()
        }
    }
}
