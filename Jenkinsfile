// Pipeline CI/CD: Git -> testes -> imagem Docker -> deploy no Kubernetes (kind)
pipeline {
    agent any

    options {
        timestamps()
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '10'))
        timeout(time: 20, unit: 'MINUTES')
    }

    parameters {
        string(name: 'CLUSTER_NAME', defaultValue: 'devops-lab', description: 'Nome do cluster kind')
        booleanParam(name: 'DEPLOY', defaultValue: true, description: 'Fazer deploy no Kubernetes?')
    }

    environment {
        IMAGE      = 'devops-lab-app'
        NAMESPACE  = 'devops-lab'
        KUBECONFIG = "${WORKSPACE}/.kubeconfig"
        // Parâmetros só viram variáveis de ambiente a partir do 2º build;
        // copiá-los aqui garante que o shell os enxergue já no 1º.
        CLUSTER_NAME = "${params.CLUSTER_NAME ?: 'devops-lab'}"
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
                script {
                    def shortSha = sh(returnStdout: true, script: 'git rev-parse --short HEAD').trim()
                    env.TAG = "${env.BUILD_NUMBER}-${shortSha}"
                }
                echo "Versão da imagem: ${env.IMAGE}:${env.TAG}"
            }
        }

        stage('Lint & Testes') {
            steps {
                sh '''
                    python3 -m venv .venv
                    . .venv/bin/activate
                    pip install --quiet -r requirements-dev.txt
                    flake8 app tests --max-line-length=100
                    mkdir -p reports
                    pytest -v --junitxml=reports/junit.xml
                '''
            }
            post {
                always {
                    junit allowEmptyResults: true, testResults: 'reports/junit.xml'
                }
            }
        }

        stage('Build da imagem Docker') {
            steps {
                sh '''
                    docker build \
                      --build-arg APP_VERSION=${TAG} \
                      -t ${IMAGE}:${TAG} \
                      -t ${IMAGE}:latest .
                '''
            }
        }

        stage('Publicar imagem no cluster') {
            when { expression { params.DEPLOY } }
            steps {
                // Em produção aqui seria um "docker push" para um registry (ECR, GHCR, Harbor...)
                sh 'kind load docker-image ${IMAGE}:${TAG} --name ${CLUSTER_NAME}'
            }
        }

        stage('Deploy no Kubernetes') {
            when { expression { params.DEPLOY } }
            steps {
                sh '''
                    kind get kubeconfig --internal --name ${CLUSTER_NAME} > ${KUBECONFIG}
                    kubectl kustomize k8s/ \
                      | sed "s|image: ${IMAGE}:latest|image: ${IMAGE}:${TAG}|" \
                      | kubectl apply -f -
                    kubectl -n ${NAMESPACE} rollout status deployment/${IMAGE} --timeout=180s
                '''
            }
        }

        stage('Smoke test') {
            when { expression { params.DEPLOY } }
            steps {
                sh '''
                    kubectl -n ${NAMESPACE} exec deploy/${IMAGE} -- \
                      python -c "import urllib.request,json; r=urllib.request.urlopen('http://localhost:5000/'); print(json.load(r))"
                '''
            }
        }
    }

    post {
        failure {
            script {
                if (params.DEPLOY && fileExists('.kubeconfig')) {
                    echo 'Falha detectada: executando rollback do deployment...'
                    sh 'kubectl -n ${NAMESPACE} rollout undo deployment/${IMAGE} || true'
                }
            }
        }
        success {
            echo "Deploy de ${env.IMAGE}:${env.TAG} concluído com sucesso!"
        }
        cleanup {
            sh 'rm -f .kubeconfig'
        }
    }
}
