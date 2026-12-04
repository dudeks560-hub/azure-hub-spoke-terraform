variable "prefix" {
  description = "Prefix for resource names"
  type        = string
  default     = "lab-hs"
}

variable "location" {
  description = "Azure region"
  type        = string
  default     = "polandcentral"
}

variable "vm_size" {
  description = "Virtual machine size"
  type        = string
  default     = "Standard_B2als_v2"
}

variable "admin_username" {
  description = "SSH admin username"
  type        = string
  default     = "azureuser"
}