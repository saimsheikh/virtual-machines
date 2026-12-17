packer {
  required_plugins {
    qemu = {
      version = ">= 1.0.0"
      source  = "github.com/hashicorp/qemu"
    }
  }
}
variable "ssh_pswd" {
  type    = string
  default = "vagrant"
}

variable "output_directory" {
  type    = string
  default = "build-suasploitable-examserver"
}

source "qemu" "suasploitable-examserver" {
  iso_url          = "https://cdimage.debian.org/mirror/cdimage/archive/12.14.0/amd64/iso-cd/debian-12.14.0-amd64-netinst.iso"
  iso_checksum     = "adfcbb50782af99d457467f9b38c9e0fb3b1b6e211e0202f099aa58874b3f923"
  output_directory = "${var.output_directory}"
  shutdown_command = "echo '${var.ssh_pswd}'  | sudo -S /sbin/shutdown -hP now"
  disk_size        = "10G"
  format           = "qcow2"
  cpus             = "1"
  memory           = "1024"
  accelerator      = "kvm"
  http_directory   = "http"
  http_port_min    = "9000"
  http_port_max    = "9010"
  ssh_username     = "vagrant"
  ssh_password     = "${var.ssh_pswd}"
  ssh_timeout      = "150m"
  host_port_min    = "2000"
  host_port_max    = "2010"
  vm_name          = "suasploitable_examserver.qcow2"
  net_device       = "virtio-net"
  disk_interface   = "virtio"
  boot_wait        = "5s"
  headless         = "true"
  boot_command = [
    "<down><tab>",
    "preseed/url=http://{{ .HTTPIP }}:{{ .HTTPPort }}/suasploitable-basic-preseed.cfg ",
    "language=en locale=de_DE.UTF-8 ",
    "country=DE keymap=de ",
    "hostname=examserver domain=example.com ",
  "<enter><wait>"]
}

build {
  sources = ["source.qemu.suasploitable-examserver"]

  provisioner "shell" {
    execute_command = "echo 'packer' | sudo -S env {{ .Vars }} {{ .Path }}"
    inline = ["hostnamectl set-hostname examserver.suaseclab.de"]
  }

  provisioner "shell" {
    execute_command = "echo 'packer' | sudo -S env {{ .Vars }} {{ .Path }}"
    scripts = [
      "scripts/environments/suasploitable-examserver.sh",
      "scripts/environments/suasploitable-examserver-portal.sh"

    ]
  }

  provisioner "file" {
    source      = "/tmp/flags.txt"
    destination = "${var.output_directory}/"
    direction   = "download"
  }
}
