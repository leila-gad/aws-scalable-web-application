# Scalable Web Application on AWS

## 1. Project Overview

### Objective

Build a scalable, highly available and secure web application infrastructure on AWS using Terraform.

The project aims to demonstrate how to design and deploy a real-world cloud architecture that can:

- Handle increasing application traffic.
- Distribute requests across multiple EC2 instances.
- Scale compute capacity automatically.
- Remain available if an Availability Zone experiences a failure.
- Store application data securely.
- Monitor infrastructure health and performance.
- Protect application traffic using AWS security services.

### Main AWS Services

| Category | AWS Services |
|---|---|
| Networking | VPC, Subnets, Internet Gateway, NAT Gateway, Route Tables |
| Compute | EC2, Launch Template, Auto Scaling Group |
| Load Balancing | Application Load Balancer, Target Group, Listener |
| Database | Amazon RDS for MySQL |
| Security | IAM, Security Groups, NACLs, KMS, Secrets Manager |
| HTTPS | AWS Certificate Manager |
| Web Protection | AWS WAF |
| Content Delivery | Amazon CloudFront |
| DNS | Amazon Route 53 |
| Monitoring | Amazon CloudWatch, Amazon SNS |
| Management | AWS Systems Manager Session Manager |

---

# 2. Architecture Design

## 2.1 High-Level Architecture

The application follows a multi-tier architecture:

1. **Entry layer:** Route 53, CloudFront and AWS WAF.
2. **Network layer:** VPC, public and private subnets, routing and gateways.
3. **Application layer:** ALB, EC2 and Auto Scaling Group.
4. **Database layer:** Amazon RDS.
5. **Security layer:** IAM, Security Groups, KMS, Secrets Manager and ACM.
6. **Monitoring layer:** CloudWatch and SNS.

### Request flow

User → Route 53 (DNS resolution) → CloudFront (content delivery and caching) → Application Load Balancer → EC2 instances → RDS database.

AWS WAF protects the web entry point. HTTPS certificates are provided through ACM.

CloudFront should be configured as the public entry point, with the ALB as its origin. Direct access to the ALB should be restricted if we want to ensure requests cannot bypass CloudFront and its WAF protection.

## 2.2 Network Architecture

We will use a custom VPC distributed across two Availability Zones.

**Initial network configuration:**

| Component | CIDR |
|---|---|
| VPC | `10.0.0.0/16` |
| Public Subnet A | `10.0.0.0/24` |
| Public Subnet B | `10.0.1.0/24` |
| Private App Subnet A | `10.0.10.0/24` |
| Private App Subnet B | `10.0.11.0/24` |
| Private DB Subnet A | `10.0.20.0/24` |
| Private DB Subnet B | `10.0.21.0/24` |

Each subnet belongs to one Availability Zone.

### Subnet responsibilities

| Subnet | Purpose |
|---|---|
| Public A and B | Internet-facing Application Load Balancer and NAT Gateway |
| Private App A and B | EC2 application instances |
| Private DB A and B | RDS database subnet group |

### Networking resources

| Terraform resource | Purpose | Important parameters |
|---|---|---|
| `aws_vpc` | Creates the isolated network | `cidr_block`, `enable_dns_support`, `enable_dns_hostnames`, `tags` |
| `aws_subnet` | Creates each subnet | `vpc_id`, `cidr_block`, `availability_zone`, `map_public_ip_on_launch`, `tags` |
| `aws_internet_gateway` | Provides internet connectivity to the VPC | `vpc_id`, `tags` |
| `aws_route_table` | Defines network traffic routes | `vpc_id`, `route`, `tags` |
| `aws_route_table_association` | Associates a route table with a subnet | `subnet_id`, `route_table_id` |
| `aws_eip` | Allocates a static public IPv4 address | `domain`, `tags` |
| `aws_nat_gateway` | Allows private resources to access the internet outbound | `allocation_id`, `subnet_id`, `tags` |

### Routing decisions

**Public route table**

- VPC local route: `10.0.0.0/16 → local`
- Internet route: `0.0.0.0/0 → Internet Gateway`

**Private application route table**

- VPC local route.
- Internet route: `0.0.0.0/0 → NAT Gateway`

**Private database route table**

- VPC local route only.
- No default internet route.

The NAT Gateway is initially planned in one public subnet to reduce learning costs. A production design requiring Availability Zone-level resilience would generally use a NAT Gateway per AZ.

---

# 3. Compute Layer – EC2

## 3.1 Purpose

Amazon EC2 provides the virtual machines that run the web application.

Our application instances will be placed in private application subnets. They will receive requests from the Application Load Balancer rather than directly from the internet.

## 3.2 EC2 configuration parameters

| Parameter | Initial decision / explanation |
|---|---|
| AMI | Ubuntu Server |
| Architecture | 64-bit x86, subject to application compatibility |
| Instance type | Small development instance; finalize after checking availability and cost |
| Subnet | Private application subnet |
| Public IP | Disabled |
| Security Group | Application Security Group |
| Root volume | 20 GB initially |
| Volume type | General Purpose SSD (`gp3`) |
| Encryption | Enabled |
| IAM role | EC2 role for AWS service access |
| Access method | Systems Manager Session Manager |
| User data | Script for initial application/server setup |
| Metadata | Require IMDSv2 |
| Tags | Project, Environment, Name |

## 3.3 Terraform resources

| Terraform resource | Purpose |
|---|---|
| `aws_launch_template` | Defines the EC2 configuration used by Auto Scaling |
| `aws_autoscaling_group` | Maintains and scales the EC2 fleet |
| `aws_iam_role` | Defines the EC2 service role |
| `aws_iam_instance_profile` | Makes the IAM role available to EC2 |
| `aws_iam_role_policy_attachment` | Attaches required IAM policies |

The EC2 instances will be created and managed through the Auto Scaling Group rather than as individually maintained instances.

---

# 4. Load Balancing – Application Load Balancer

## 4.1 Purpose

The Application Load Balancer distributes incoming HTTP/HTTPS requests across healthy EC2 instances.

It improves availability and prevents all requests from reaching a single instance.

## 4.2 ALB configuration

| Parameter | Project decision |
|---|---|
| Name | `web-app-alb` |
| Load balancer type | Application |
| Scheme | Internet-facing |
| IP address type | IPv4 |
| Subnets | Two public subnets in different AZs |
| Security Group | ALB Security Group |
| HTTP | Port 80 |
| HTTPS | Port 443 |
| Deletion protection | Disabled initially for easier cleanup |

## 4.3 Target Group

The Target Group identifies the application instances that receive requests.

| Parameter | Project decision |
|---|---|
| Target type | Instance |
| Protocol | HTTP |
| Port | 80 |
| VPC | Project VPC |
| Health check protocol | HTTP |
| Health check path | `/health` |
| Healthy status code | 200 |
| Health check interval | 30 seconds initially |
| Healthy threshold | 2 |
| Unhealthy threshold | 2 |

The application must actually expose the `/health` endpoint.

## 4.4 Listener

A listener receives connections on a specified port and defines what happens to them.

Planned configuration:

- HTTP listener: port 80, redirect to HTTPS.
- HTTPS listener: port 443, use an ACM certificate and forward to the application Target Group.

## 4.5 Terraform resources

| Terraform resource | Purpose |
|---|---|
| `aws_lb` | Creates the Application Load Balancer |
| `aws_lb_target_group` | Defines the application targets and health checks |
| `aws_lb_listener` | Defines HTTP/HTTPS listeners |
| `aws_lb_listener_rule` | Defines optional routing rules |
| `aws_autoscaling_attachment` | Connects the Auto Scaling Group to the Target Group |

---

# 5. Auto Scaling

## 5.1 Purpose

Auto Scaling automatically adjusts the number of EC2 instances according to demand.

For example, when application traffic increases, additional EC2 instances can be launched.

When demand decreases, unnecessary instances can be removed.

## 5.2 Configuration parameters

| Parameter | Meaning |
|---|---|
| Minimum capacity | Minimum number of EC2 instances |
| Desired capacity | Number of instances initially maintained |
| Maximum capacity | Maximum number of instances allowed |
| Availability Zones | Application subnets across two AZs |
| Health check type | EC2 or ELB |
| Health check grace period | Time allowed for a new instance to initialize |
| Scaling policy | Defines when to scale out or scale in |
| Target tracking | Can maintain a target metric such as average CPU utilization |

Initial capacity values will be selected during implementation after considering application requirements and cost.

## 5.3 Terraform resources

- `aws_autoscaling_group`
- `aws_launch_template`
- `aws_autoscaling_policy`

---

# 6. Database Layer – Amazon RDS

## 6.1 Purpose

The database stores persistent application information such as:

- Customers.
- Products.
- Orders.
- Transactions.

We will use Amazon RDS with MySQL because the application has structured, relational data.

## 6.2 Important database concepts

| Concept | Meaning |
|---|---|
| Database engine | Database software, such as MySQL or PostgreSQL |
| Engine version | Specific release of the database software |
| DB instance class | Compute capacity (CPU and RAM) |
| Storage | Disk space allocated to store database data |
| DB instance | The managed RDS database resource |

## 6.3 RDS configuration parameters

| Parameter | Project decision / explanation |
|---|---|
| Engine | MySQL |
| Engine version | Supported stable version compatible with the application |
| Instance class | Small development class, subject to availability and cost |
| Allocated storage | 20 GB initially |
| Storage type | General Purpose SSD |
| Multi-AZ | Planned for high availability |
| Public accessibility | Disabled |
| Port | 3306 |
| Database subnet group | Private DB subnets in two AZs |
| Security Group | RDS Security Group |
| Encryption | Enabled |
| Backup retention | 7 days initially |
| Credentials | Stored securely using Secrets Manager |

The exact engine version and instance class must be verified before deployment.

## 6.4 Multi-AZ

Multi-AZ provides database availability by maintaining a standby database in another Availability Zone.

If the primary database becomes unavailable, RDS can perform an automatic failover.

The standard Multi-AZ standby is for availability and failover, not normal read scaling.

Read replicas are a separate option for read-heavy workloads.

## 6.5 Terraform resources

| Terraform resource | Purpose |
|---|---|
| `aws_db_subnet_group` | Defines the private subnets available to RDS |
| `aws_db_instance` | Creates and configures the managed database |
| `aws_secretsmanager_secret` | Creates the secret container |
| `aws_secretsmanager_secret_version` | Stores the secret value |

---

# 7. Security Architecture

Security is applied at different layers. Each service has a specific responsibility.

## 7.1 IAM

IAM controls who or what can access AWS services and perform actions.

| Component | Purpose |
|---|---|
| IAM Role | Identity assumed by an AWS service |
| IAM Policy | Defines allowed or denied actions |
| Trust Policy | Defines who can assume a role |
| Instance Profile | Makes an IAM role available to EC2 |

**Project decision:** EC2 receives an IAM role with the permissions required for Systems Manager and any other necessary AWS services. Avoid embedding long-term AWS access keys in instances.

Terraform resources:

- `aws_iam_role`
- `aws_iam_policy`
- `aws_iam_role_policy_attachment`
- `aws_iam_instance_profile`

## 7.2 Security Groups

Security Groups act as stateful virtual firewalls associated with resources.

| Security Group | Inbound traffic |
|---|---|
| ALB SG | HTTP/HTTPS from permitted internet sources |
| EC2 SG | Application port 80 only from ALB SG |
| RDS SG | MySQL port 3306 only from EC2 SG |

Important parameters:

- `name`
- `description`
- `vpc_id`
- `ingress`
- `egress`
- `from_port`
- `to_port`
- `protocol`
- `cidr_blocks`
- `security_groups`
- `tags`

Terraform resource: `aws_security_group`.

For communication between application tiers, referencing the source Security Group is preferable to allowing broad CIDR ranges.

## 7.3 Network ACLs

Network ACLs are stateless firewalls applied at the subnet level.

They support both allow and deny rules.

Important parameters:

- `vpc_id`
- `subnet_ids` through associations
- `rule_number`
- `protocol`
- `rule_action`
- `cidr_block`
- `from_port`
- `to_port`

Terraform resources:

- `aws_network_acl`
- `aws_network_acl_rule`
- `aws_network_acl_association`

**Project decision:** Start with the default NACLs. Custom NACL rules are not initially required.

## 7.4 KMS

AWS Key Management Service manages cryptographic keys used by AWS services for encryption.

It can support encryption for EBS and RDS.

Important parameters:

- `description`
- `key_usage`
- `customer_master_key_spec`
- `enable_key_rotation`
- `deletion_window_in_days`
- `tags`

Terraform resources:

- `aws_kms_key`
- `aws_kms_alias`

**Project decision:** Enable storage encryption. A customer-managed KMS key is optional; AWS-managed keys may be sufficient for the initial implementation.

## 7.5 Secrets Manager

Secrets Manager securely stores sensitive information such as database credentials and application API keys.

Important parameters:

- Secret name.
- Description.
- KMS key, if using a custom key.
- Recovery window.
- Secret value.
- Rotation configuration, if required.

The EC2 IAM role must have permission to retrieve only the necessary secret.

## 7.6 Systems Manager Session Manager

Session Manager provides secure terminal access to EC2 without requiring a public IP, SSH port 22 or a manually managed SSH private key.

Requirements include:

- SSM Agent on the instance.
- Appropriate EC2 IAM permissions.
- Network connectivity to Systems Manager endpoints, through internet/NAT or VPC endpoints.

Terraform resources can include IAM policies and `aws_ssm_*` resources where configuration is required.

---

# 8. HTTPS and Web Protection

## 8.1 AWS Certificate Manager (ACM)

ACM manages TLS certificates used to enable HTTPS.

Project configuration:

- Domain name.
- Certificate validation method.
- DNS validation records.
- Certificate region appropriate to the endpoint.

Important regional consideration:

- ALB certificate: same AWS Region as the ALB.
- CloudFront certificate: ACM certificate in `us-east-1`.

Terraform resources:

- `aws_acm_certificate`
- `aws_acm_certificate_validation`
- `aws_route53_record` for DNS validation when using Route 53.

A real domain name is required for a public certificate.

## 8.2 AWS WAF

AWS WAF inspects incoming web requests and can allow, block or monitor them according to rules.

It can protect against common web attacks such as SQL injection and cross-site scripting.

Project decision:

- Attach WAF to CloudFront.
- Use AWS Managed Rules where appropriate.
- Restrict direct access to the ALB so traffic cannot bypass CloudFront protection.

Terraform resources:

- `aws_wafv2_web_acl`
- `aws_wafv2_web_acl_association` where applicable.

CloudFront-scoped WAF resources require the appropriate global-scope configuration.

---

# 9. Content Delivery and DNS

## 9.1 Amazon CloudFront

CloudFront is a content delivery network that caches content closer to users.

Benefits:

- Reduced latency.
- Faster delivery of static content.
- Reduced repeated requests to the origin.
- Integration with AWS WAF.

Project configuration:

- Distribution.
- ALB origin.
- Cache behaviors.
- Allowed HTTP methods.
- HTTPS viewer certificate.
- Origin access/restriction strategy.
- Logging and price class, where appropriate.

Terraform resource: `aws_cloudfront_distribution`.

## 9.2 Amazon Route 53

Route 53 provides DNS hosting and routing.

It maps our application domain name to the CloudFront distribution.

Important configuration:

- Hosted zone.
- Domain name.
- DNS record name.
- Record type.
- Alias target.

Terraform resources:

- `aws_route53_zone`
- `aws_route53_record`

---

# 10. Monitoring – Amazon CloudWatch

## 10.1 Purpose

CloudWatch monitors infrastructure health and performance.

It collects metrics and logs and allows us to create alarms that detect problems.

## 10.2 Main concepts

| Concept | Meaning |
|---|---|
| Metrics | Numerical measurements, such as CPU usage |
| Logs | Records of application and system activity |
| Alarms | Conditions that trigger actions when thresholds are reached |
| Dashboards | Visual displays of monitoring information |

## 10.3 Metrics to monitor

| Resource | Metric | Purpose |
|---|---|---|
| EC2 | CPUUtilization | Monitor CPU usage |
| EC2 | NetworkIn / NetworkOut | Monitor network traffic |
| ALB | RequestCount | Monitor incoming requests |
| ALB | UnHealthyHostCount | Detect unhealthy targets |
| RDS | CPUUtilization | Monitor database CPU usage |
| RDS | FreeStorageSpace | Monitor remaining storage |

Basic EC2 metrics are available through CloudWatch. The CloudWatch Agent can be installed when we need additional operating-system metrics and application logs.

## 10.4 CloudWatch alarm parameters

Important parameters:

- `alarm_name`
- `comparison_operator`
- `evaluation_periods`
- `metric_name`
- `namespace`
- `period`
- `statistic`
- `threshold`
- `alarm_actions`
- `ok_actions`

Example: create an alarm when average EC2 CPU utilization exceeds 80% for a defined evaluation period.

## 10.5 Terraform resources

| Terraform resource | Purpose |
|---|---|
| `aws_cloudwatch_metric_alarm` | Creates monitoring alarms |
| `aws_cloudwatch_dashboard` | Creates monitoring dashboards |
| `aws_cloudwatch_log_group` | Stores logs |
| `aws_sns_topic` | Creates notification destination |
| `aws_sns_topic_subscription` | Subscribes an email or endpoint |

---

# 11. Terraform Project Structure

The project uses Terraform modules to organize infrastructure into logical components.

```text
aws-scalable-web-application/
│
├── diagrams/
│   └── architecture.png
│
├── terraform/
│   ├── providers.tf
│   ├── versions.tf
│   ├── main.tf
│   ├── variables.tf
│   ├── terraform.tfvars
│   ├── outputs.tf
│   │
│   └── modules/
│       ├── networking/
│       │   ├── main.tf
│       │   ├── variables.tf
│       │   └── outputs.tf
│       │
│       ├── security/
│       │   ├── main.tf
│       │   ├── variables.tf
│       │   └── outputs.tf
│       │
│       ├── compute/
│       │   ├── main.tf
│       │   ├── variables.tf
│       │   └── outputs.tf
│       │
│       ├── load_balancer/
│       │   ├── main.tf
│       │   ├── variables.tf
│       │   └── outputs.tf
│       │
│       ├── database/
│       │   ├── main.tf
│       │   ├── variables.tf
│       │   └── outputs.tf
│       │
│       └── monitoring/
│           ├── main.tf
│           ├── variables.tf
│           └── outputs.tf
│
├── README.md
└── .gitignore
```

## 11.1 Root module

The root module coordinates the entire project.

| File | Responsibility |
|---|---|
| `providers.tf` | Configures AWS provider |
| `versions.tf` | Defines Terraform and provider version requirements |
| `main.tf` | Calls the child modules |
| `variables.tf` | Declares project-level input variables |
| `terraform.tfvars` | Supplies actual variable values |
| `outputs.tf` | Exposes useful deployment outputs |

## 11.2 Child modules

Each child module manages one infrastructure component.

For example, the networking module contains VPC, subnets, gateways and route tables.

- `main.tf`: defines the resources.
- `variables.tf`: declares the inputs accepted by the module.
- `outputs.tf`: exposes values needed by other modules.

A variable is a configurable input value. A module is a reusable group of infrastructure configuration.

---

# 12. Terraform Fundamentals

We will use Terraform as our primary Infrastructure as Code tool.

### Provider

The provider allows Terraform to communicate with AWS.

Initial provider configuration:

```hcl
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = "eu-west-3"
}
```

The AWS provider source is `hashicorp/aws`. The version constraint `~> 6.0` allows compatible 6.x releases while excluding 7.x.

### Important Terraform concepts

| Concept | Explanation |
|---|---|
| Provider | Connects Terraform to AWS |
| Resource | Defines infrastructure to create or manage |
| Data source | Reads information about existing infrastructure |
| Variable | Provides configurable input |
| Local | Defines reusable expressions inside a module |
| Output | Exposes useful values |
| Module | Groups reusable Terraform configuration |
| State | Tracks Terraform-managed infrastructure |
| Dependency | Defines resource creation relationships |
| Plan | Previews proposed infrastructure changes |
| Apply | Executes approved changes |
| Destroy | Removes managed infrastructure |

### Main Terraform commands

```bash
terraform init
terraform fmt -recursive
terraform validate
terraform plan
terraform apply
terraform destroy
```

The Terraform state file contains information about managed resources and must be protected. It should not be committed to Git.

---

# 13. Implementation Methodology

We will implement the project progressively.

For each component:

1. Understand its purpose.
2. Identify the required AWS configuration parameters.
3. Understand the available alternatives and trade-offs.
4. Define the Terraform resources.
5. Declare the necessary variables.
6. Implement the module.
7. Run Terraform formatting and validation.
8. Review the execution plan.
9. Deploy only after reviewing the expected cost and obtaining approval.
10. Verify the resource using AWS CLI and the AWS Console.

### Planned implementation order

1. Terraform project setup and provider configuration.
2. Networking module.
3. Security module.
4. Compute and Auto Scaling module.
5. Application Load Balancer module.
6. Database module.
7. Monitoring module.
8. CloudFront, WAF, Route 53 and ACM integration.
9. Testing, validation and documentation.

Some dependencies may require us to implement parts of security and networking together.

---

# 14. Cost and Deployment Considerations

This is a learning project, but several resources can generate charges.

Pay particular attention to:

- EC2 instances.
- NAT Gateway and its data processing.
- Application Load Balancer.
- RDS, especially Multi-AZ.
- Public IPv4 addresses.
- CloudFront requests and data transfer.
- AWS WAF rules and requests.
- CloudWatch logs and alarms.

Before deployment:

- Check the AWS Pricing Calculator.
- Choose small development resources where appropriate.
- Avoid creating unnecessary resources.
- Review Terraform plans before applying.
- Destroy resources when they are no longer needed.
- Never commit credentials, secret values or Terraform state to Git.

Some advanced components can be introduced later if the initial budget is limited.

---

# 15. Final Project Goals

By completing this project, we aim to demonstrate practical skills in:

- AWS network architecture and subnet design.
- EC2 provisioning and compute management.
- Load balancing and automatic scaling.
- Managed relational databases and high availability.
- IAM and network security.
- HTTPS, web protection and content delivery.
- Infrastructure monitoring and alerting.
- Terraform modules, variables, outputs and state management.
- Infrastructure deployment, validation and troubleshooting.

**The objective is not simply to deploy AWS resources. It is to understand why each resource is needed, how it communicates with the others, and how to build and manage the architecture using professional Infrastructure as Code practices.**