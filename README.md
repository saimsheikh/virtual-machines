SUASecLab Virtual Machines
==========================

This repository defines the virtual machines available in the SUASecLab.
The VMs are defined by using HashiCorp (packer) language and bash scripts.
You have to install [packer](https://www.packer.io/) to build them.

Procedure
---------

First the dependencies have to be downloaded:

```
./download-dependencies.sh
```

Furthermore, you have to create TLS certificates:

```
cd files/ca
./ca.sh
```

Then you can start building the VMs:

```
packer build <FILE>
```

You can change the default passwords with the following script:

````
./change_password.sh <NEW_PASSWORD>
````
Currently there are the following VMs available:

| Name        | File                | Description                                                                                  |
|-------------|---------------------|----------------------------------------------------------------------------------------------|
| iotlab      | iotlab.pkr.hcl      | Sets up a build enviroment based on Debian for Contiki-NG (Cooja simulator + RE-Mote)        |
| heaven      | heaven.pkr.hcl      | Basic VM for programming (Python, C, C++, Java, PHP) and getting familiar with GNU/Linux     |
| heaven-exam | heaven-exam.pkr.hcl | Heaven VM configured for performing exams (no networking tools, no web development)          |
| kali        | kali.pkr.hcl        | Kali Linux VM for the ethical hacking course. Set up with XFCE desktop and standard programs |
| opensis | opensis.pkr.hcl | Debian 13 VM running vulnerable OpenSIS Classic 9.1 for the SUASecLab Stage 1 exercise. |
| suasploitable-basic| suasploitable-basic.pkr.hcl | A very vulnerable VM used to teach ethical hacking|
|suasploitable-cloud | suasploitable-cloud.pkr.hcl | A VM used to teach ethical hacking. Installs a cloud application (either Nextcloud or SeaFile, which one is deceided on randomly). Nextcloud randomly uses either Apache or NGINX as web server. Contains randomly selected security vulnerabilities.|
|suasploitable-cms | suasploitable-cms.pkr.hcl | A VM used to teach ethical hacking. Installs a content management system. Either Drupal or Wordpress is installed randomly, using either Apache or NGINX as web server. Contains randomly selected security vulnerabilities.|
|suasploitable-devbox | suasploitable-devbox.pkr.hcl | A VM used to teach ethical hacking. Installs services that can be used for CI/CD.|

For building the exam machine, the `pushExam.sh` file in  the `files` directory must be replaced with the correct one:

`cp ../configuration/pushExam.sh ./files/`

OpenSIS
-------

The OpenSIS VM provides a Debian 13 environment running OpenSIS Classic
version 9.1. The application source is pinned to commit
`53407797404f05612b774e233bec52951986013b`.

The exercise focuses on **CVE-2025-22930**, a reported SQL injection
vulnerability involving the `groupid` parameter in
`/messaging/Group.php` (CWE-89). The NVD lists OpenSIS versions 7.0 through
9.1 as affected.

Build the VM with:

```bash
packer build opensis.pkr.hcl

```

The Stage 1 flag is:

`FLAG{opensis_stage1_initial_access}`

Administrator credentials are stored inside the VM at:

`/root/opensis/admin-credentials.txt`

References:
- https://nvd.nist.gov/vuln/detail/CVE-2025-22930
- https://github.com/OS4ED/openSIS-Classic

**Safety:** This VM is intended for controlled security education and testing. Run it only in an isolated lab environment, not on a public or production network.
