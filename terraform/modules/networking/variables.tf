
# ==========================================
# GENERAL CONFIGURATION
# ==========================================

variable "project_name" {
  description = "Name of the project"
  type        = string
  default     = "aws-scalable-web-app"
}

variable "environment" {
  description = "Deployment environment"
  type        = string
  default     = "dev"
}

variable "tags" {
  description = "Additional tags applied to networking resources"
  type        = map(string)
  default     = {}
}


# ==========================================
# VPC CONFIGURATION
# ==========================================

variable "vpc_cidr" {
  description = "IPv4 CIDR block of the VPC"
  type        = string
  default     = "10.0.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "The VPC CIDR must be a valid IPv4 CIDR block."
  }
}

variable "enable_dns_support" {
  description = "Enable DNS resolution inside the VPC"
  type        = bool
  default     = true
}

variable "enable_dns_hostnames" {
  description = "Enable DNS hostnames for resources in the VPC"
  type        = bool
  default     = true
}


# ==========================================
# AVAILABILITY ZONES
# ==========================================

variable "availability_zones" {
  description = "Availability Zones used by the networking module"
  type        = list(string)
  default     = ["eu-west-3a", "eu-west-3b"]

  validation {
    condition     = length(var.availability_zones) == 2
    error_message = "This project is configured to use exactly two Availability Zones."
  }
}


# ==========================================
# SUBNET CONFIGURATION
# ==========================================

variable "public_subnet_cidrs" {
  description = "CIDR blocks for public subnets"
  type        = list(string)
  default     = ["10.0.0.0/24", "10.0.1.0/24"]

  validation {
    condition     = length(var.public_subnet_cidrs) == length(var.availability_zones)
    error_message = "Provide one public subnet CIDR for each Availability Zone."
  }
}

variable "private_app_subnet_cidrs" {
  description = "CIDR blocks for private application subnets"
  type        = list(string)
  default     = ["10.0.10.0/24", "10.0.11.0/24"]

  validation {
    condition     = length(var.private_app_subnet_cidrs) == length(var.availability_zones)
    error_message = "Provide one private application subnet CIDR for each Availability Zone."
  }
}

variable "private_db_subnet_cidrs" {
  description = "CIDR blocks for private database subnets"
  type        = list(string)
  default     = ["10.0.20.0/24", "10.0.21.0/24"]

  validation {
    condition     = length(var.private_db_subnet_cidrs) == length(var.availability_zones)
    error_message = "Provide one private database subnet CIDR for each Availability Zone."
  }
}


# ==========================================
# NAT GATEWAY CONFIGURATION
# ==========================================

variable "enable_nat_gateway" {
  description = "Whether to create a NAT Gateway"
  type        = bool
  default     = true
}

variable "single_nat_gateway" {
  description = "Use one NAT Gateway shared by the private application subnets"
  type        = bool
  default     = true
}
