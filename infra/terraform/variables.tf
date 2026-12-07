variable "prefix" {
  type        = string
  default     = "statlab"
  description = "Name prefix for every Azure resource (lowercase letters and digits)."

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{2,15}$", var.prefix))
    error_message = "Use 3 to 16 lowercase letters and digits, starting with a letter."
  }
}

variable "location" {
  type        = string
  default     = "southeastasia"
  description = "Azure region. Azure for Students allows only some regions."
}

variable "vm_size" {
  type        = string
  default     = "Standard_B1s"
  description = "VM size. B1s (1 vCPU, 1 GiB RAM) is the cheapest; the VM adds 2 GiB swap."
}

variable "admin_username" {
  type    = string
  default = "azureuser"
}

variable "ssh_public_key_path" {
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
  description = "Public key installed on the VM for SSH login."
}

variable "ssh_allowed_cidr" {
  type        = string
  default     = ""
  description = "Address allowed to SSH, e.g. 203.0.113.10/32. Empty keeps port 22 closed."
}

variable "dockerhub_user" {
  type        = string
  default     = "praveenethi02"
  description = "Docker Hub account that holds statlab-backend and statlab-frontend."
}

variable "image_tag" {
  type        = string
  default     = "latest"
  description = "Image tag to run: latest or a Jenkins build number."
}
