#!/bin/bash

set -euo pipefail

# ---------- Error Handler ----------
error_exit() {
    echo "[ERROR] $1" >&2
    exit 1
}

# ---------- Install AWS CLI ----------
install_awscli() {
    echo "AWS CLI not found. Installing AWS CLI v2..."

    # Install unzip if missing
    sudo apt-get update -y &> /dev/null
    sudo apt-get install -y unzip curl &> /dev/null

    # Download AWS CLI
    curl -s "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"

    # Extract and install
    unzip -q awscliv2.zip
    sudo ./aws/install --update &> /dev/null

    # Cleanup
    rm -rf awscliv2.zip aws

    echo "AWS CLI installed successfully"
    aws --version
}

# ---------- Check AWS CLI ----------
check_aws() {
    if ! command -v aws &> /dev/null; then
        install_awscli
    else
        echo "AWS CLI is already installed"
        aws --version
    fi
}

# ---------- Check AWS Credentials ----------
check_credentials() {
    aws sts get-caller-identity &> /dev/null || error_exit "AWS credentials are not configured. Run: aws configure"
}

# ---------- Wait for EC2 ----------
wait_for_instance() {
    local instance_id="$1"

    echo "Waiting for instance $instance_id to become running..."

    while true; do
        state=$(aws ec2 describe-instances \
            --instance-ids "$instance_id" \
            --query 'Reservations[0].Instances[0].State.Name' \
            --output text 2>/dev/null) || error_exit "Unable to get instance state"

        echo "Current state: $state"

        if [[ "$state" == "running" ]]; then
            echo "Instance is running"
            break
        fi

        sleep 10
    done
}

# ---------- Create EC2 ----------
create_ec2() {
    local ami_id="$1"
    local instance_type="$2"
    local key_name="$3"
    local subnet_id="$4"
    local sg_id="$5"
    local instance_name="$6"

    echo "Creating EC2 instance..."

    instance_id=$(aws ec2 run-instances \
        --image-id "$ami_id" \
        --instance-type "$instance_type" \
        --key-name "$key_name" \
        --subnet-id "$subnet_id" \
        --security-group-ids "$sg_id" \
        --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$instance_name}]" \
        --query 'Instances[0].InstanceId' \
        --output text 2>/tmp/ec2_error.log)

    # Check if instance was created
    if [[ -z "${instance_id:-}" || "$instance_id" == "None" ]]; then
        echo "AWS Error:"
        cat /tmp/ec2_error.log
        error_exit "EC2 instance creation failed"
    fi

    echo "EC2 instance created successfully"
    echo "Instance ID: $instance_id"

    wait_for_instance "$instance_id"
}

# ---------- Main ----------
main() {
    check_aws
    check_credentials

    # Replace these values with your own AWS resources
    AMI_ID="ami-01a00762f46d584a1"
    INSTANCE_TYPE="c7i-flex.large"
    KEY_NAME="jenkins-keypair-pem"
    SUBNET_ID="subnet-07d7533a27fa1cdea"
    SECURITY_GROUP_ID="sg-0cdacaf210e19aef0"
    INSTANCE_NAME="Shell-Script-Demo"

    create_ec2 \
        "$AMI_ID" \
        "$INSTANCE_TYPE" \
        "$KEY_NAME" \
        "$SUBNET_ID" \
        "$SECURITY_GROUP_ID" \
        "$INSTANCE_NAME"

    echo "EC2 creation completed successfully"
}

main "$@"
