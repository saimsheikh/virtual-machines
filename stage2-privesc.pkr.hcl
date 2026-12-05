variable "ssh_password" {
  type    = string
  default = "TH3P455W0RD"
}

variable "output_directory" {
  type    = string
  default = "build-stage2-privesc"
}

source "qemu" "stage2-privesc" {
  iso_url          = "https://cdimage.debian.org/debian-cd/current/amd64/iso-cd/debian-13.8.0-amd64-netinst.iso"
  iso_checksum     = "sha256:3770c7a54890f7574a68a8b402e553806a81d6bccfb379554caad3a9a857931e"
  output_directory = "${var.output_directory}"
  shutdown_command = "echo '${var.ssh_password}' | sudo -S /sbin/shutdown -hP now"
  disk_size        = "25G"
  format           = "qcow2"
  cpus             = "2"
  memory           = "2048"
  accelerator      = "kvm"
  http_directory   = "http"
  http_port_min    = "9000"
  http_port_max    = "9010"
  ssh_username     = "laboratory"
  ssh_password     = "${var.ssh_password}"
  ssh_timeout      = "60m"
  host_port_min    = "2000"
  host_port_max    = "2010"
  vm_name          = "stage2_privesc.qcow2"
  net_device       = "virtio-net"
  disk_interface   = "virtio"
  boot_wait        = "5s"
  headless         = "true"
  boot_command = [
    "<down><tab>",
    "preseed/url=http://{{ .HTTPIP }}:{{ .HTTPPort }}/stage2-preseed.cfg ",
    "language=en locale=en_US.UTF-8 ",
    "country=US keymap=de ",
    "hostname=stage2-privesc domain=dv-campus.local ",
    "<enter><wait>"
  ]
}

build {
  sources = ["source.qemu.stage2-privesc"]

  provisioner "shell" {
    environment_vars = ["DEBIAN_FRONTEND=noninteractive"]
    execute_command  = "echo '${var.ssh_password}' | sudo -S env {{ .Vars }} {{ .Path }}"
    scripts = [
      "scripts/environments/stage2-privesc.sh"
    ]
  }

  provisioner "file" {
    source      = "/tmp/stage2_flags_and_creds.txt"
    destination = "${var.output_directory}/stage2_flags_and_creds.txt"
    direction   = "download"
  }
}
