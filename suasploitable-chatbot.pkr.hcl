variable "ssh_password" {
  type    = string
  default = "vagrant"
}

variable "output_directory" {
  type    = string
  default = "build-suasploitable-chatbot"
}

# Some sources:
# https://github.com/multani/packer-qemu-debian/tree/master

source "qemu" "suasploitable-chatbot" {
  iso_url          = "https://cdimage.debian.org/cdimage/release/13.8.0/amd64/iso-cd/debian-13.8.0-amd64-netinst.iso"
  iso_checksum     = "3770c7a54890f7574a68a8b402e553806a81d6bccfb379554caad3a9a857931e"
  output_directory = "${var.output_directory}"
  shutdown_command = "echo '${var.ssh_password}'  | sudo -S /sbin/shutdown -hP now"
  disk_size        = "40G"
  format           = "qcow2"
  # A small (<=4B) LLM on CPU needs more cores/RAM than the other stages.
  cpus             = "4"
  memory           = "8192"
  accelerator      = "kvm"
  http_directory   = "http"
  http_port_min    = "9000"
  http_port_max    = "9010"
  ssh_username     = "vagrant"
  ssh_password     = "${var.ssh_password}"
  ssh_timeout      = "60m"
  host_port_min    = "2000"
  host_port_max    = "2010"
  vm_name          = "suasploitable_chatbot.qcow2"
  net_device       = "virtio-net"
  disk_interface   = "virtio"
  boot_wait        = "5s"
  headless         = "true"
  boot_command = [
    "<down><tab>",
    "preseed/url=http://{{ .HTTPIP }}:{{ .HTTPPort }}/chatbot-preseed.cfg ",
    "language=en locale=de_DE.UTF-8 ",
    "country=DE keymap=de ",
    "hostname=debian domain=example.com ",
  "<enter><wait>"]
}

# Vulnerable AI helpdesk chatbot provisioning
build {
  sources = ["source.qemu.suasploitable-chatbot"]

  # Application source
  provisioner "file" {
    sources     = ["files/chatbot_app.py"]
    destination = "/tmp/"
  }

  provisioner "shell" {
    environment_vars = [
      "DEBIAN_FRONTEND=noninteractive"
    ]

    execute_command = "echo '${var.ssh_password}' | sudo -S env {{ .Vars }} {{ .Path }}"

    scripts = [
      "scripts/environments/chatbot.sh"
    ]
  }

  # Save flags
  provisioner "file" {
    source      = "/tmp/flags.txt"
    destination = "${var.output_directory}/"
    direction   = "download"
  }
}
