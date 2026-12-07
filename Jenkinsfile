// CI pipeline (Jenkins job: statlab-ci). Deployment lives in Jenkinsfile.cd.
pipeline {
    agent { label 'rootless-docker' }
    options {
        disableConcurrentBuilds()
        timeout(time: 30, unit: 'MINUTES')
    }
    triggers { pollSCM('* * * * *') }
    environment {
        IMAGE_TAG = "${BUILD_NUMBER}"
    }

    stages {
        stage('Test') {
            steps {
                sh '''
                    set -eu
                    NET="statlab-test-$BUILD_NUMBER"
                    DB="statlab-test-db-$BUILD_NUMBER"
                    cleanup() {
                        docker rm -f -v "$DB" >/dev/null 2>&1 || true
                        docker network rm "$NET" >/dev/null 2>&1 || true
                    }
                    trap cleanup EXIT

                    docker network create "$NET"
                    docker run -d --name "$DB" --network "$NET" \
                        -e POSTGRES_DB=statlab -e POSTGRES_USER=statlab \
                        -e POSTGRES_PASSWORD=test-only postgres:16

                    for i in $(seq 1 30); do
                        docker exec "$DB" pg_isready -h 127.0.0.1 -U statlab -d statlab && break
                        sleep 2
                    done
                    docker exec "$DB" pg_isready -h 127.0.0.1 -U statlab -d statlab

                    docker run --rm --network "$NET" \
                        -e DATABASE_URL="postgresql://statlab:test-only@$DB:5432/statlab" \
                        -v "$WORKSPACE":/src:ro python:3.13-slim sh -ec '
                            cp -r /src /tmp/app
                            cd /tmp/app
                            pip install -q -r requirements-dev.txt
                            python -m ruff check .
                            python -m unittest discover -v
                        '
                '''
            }
        }

        stage('Build Images') {
            steps {
                sh 'python3 scripts/prepare_ubuntu.py'
                withCredentials([file(credentialsId: 'statlab-env', variable: 'ENV_FILE')]) {
                    dir('ubuntu-deploy') {
                        sh 'docker compose --env-file "$ENV_FILE" build'
                    }
                }
            }
        }

        stage('Push to Docker Hub') {
            steps {
                withCredentials([usernamePassword(credentialsId: 'dockerhub-creds',
                                                  usernameVariable: 'DH_USER',
                                                  passwordVariable: 'DH_TOKEN')]) {
                    sh '''
                        set -eu
                        echo "$DH_TOKEN" | docker login -u "$DH_USER" --password-stdin
                        trap 'docker logout' EXIT
                        for app in backend frontend; do
                            docker tag "statlab-$app:ubuntu" "$DH_USER/statlab-$app:$IMAGE_TAG"
                            docker tag "statlab-$app:ubuntu" "$DH_USER/statlab-$app:latest"
                            docker push "$DH_USER/statlab-$app:$IMAGE_TAG"
                            docker push "$DH_USER/statlab-$app:latest"
                        done
                    '''
                }
            }
        }

        // CI ends here: hand the pushed tag to the separate CD pipeline.
        // wait: false frees this agent executor so the CD job can use it.
        stage('Trigger CD') {
            steps {
                build job: 'statlab-cd', wait: false,
                      parameters: [string(name: 'IMAGE_TAG', value: env.IMAGE_TAG)]
            }
        }
    }
    post {
        success { echo "CI passed: images tagged ${IMAGE_TAG} pushed to Docker Hub; statlab-cd started" }
        failure { echo 'CI failed: nothing was pushed or deployed. Check Console Output.' }
    }
}
