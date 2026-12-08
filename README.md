# alienable (ReaR edition)

Backs up a Linux server (typically a cloud VM) with
[Relax-and-Recover](https://relax-and-recover.org/) into one bootable ISO on
the server, downloads it, and restores it into a VirtualBox VM without manual
steps. The result is a working copy of the server on your own machine.

| Playbook | Runs on | Does |
|---|---|---|
| `backup.yml` | Server, as root | Installs ReaR, writes `/etc/rear/local.conf`, dumps MySQL/MariaDB, runs `rear mkbackup`, downloads the ISO, removes it from the server |
| `restore.yml` | Your machine, then the VM | Creates a VM with the server's firmware and exact disk size, boots the ISO (unattended `rear recover`), waits for the restored system, checks services and website |
| `site.yml` | Both | `backup.yml` followed by `restore.yml` |

Tested with an Ubuntu 24.04 server (ReaR 2.7).

## Requirements

- Ansible on your machine, SSH access to the server as root.
- VirtualBox (`VBoxManage`) on your machine, and free disk space for the ISO
  and for a VM disk of the server's size.
- The server: Debian/Ubuntu (ReaR is installed with `apt`).

## Configure

1. `cp inventory/hosts.example.yml inventory/hosts.yml`
2. In `inventory/hosts.yml` set `ansible_host` (the server's address) and, if
   needed, `ansible_ssh_private_key_file` for both hosts. The restored copy
   accepts the same key, since `/root/.ssh/authorized_keys` is in the backup.
3. Optional per-server settings go under the server's entry in `hosts.yml`:

| Variable | Default | Purpose |
|---|---|---|
| `rear_exclude` | `/var/tmp/*`, `/var/log/journal/*` | Paths left out of the backup |
| `rear_exclude_extra` | `[]` | More paths to leave out, on top of `rear_exclude` |
| `rear_exclude_mountpoints` | `[]` | Mount points of other disks, kept out of the backup |
| `rear_exclude_components` | `[]` | Their disks and filesystems (`/dev/sdb`, `fs:/mnt/data`), not recreated on restore |
| `cleanup_remote` | `true` | Delete the ISO and the database dump on the server after download |
| `vm_memory_mb`, `vm_cpus` | `4096`, `2` | VM size |
| `vm_ssh_port`, `vm_http_port` | `2222`, `8080` | Ports forwarded from `127.0.0.1` to the VM's 22 and 80 |
| `vm_basefolder` | `~/VirtualBox VMs` | Where the VM is created |
| `restore_timeout_s` | `3600` | How long to wait for the restore |

All defaults are in `inventory/group_vars/all.yml`. `inventory/hosts.yml` is
gitignored, so your server details stay out of the repository.

## Run

```
ansible-playbook playbooks/site.yml
```

Re-running is safe: a downloaded backup is not taken again, a VM already
restored from that backup is left alone. Restore an older backup with
`-e backup_id=YYYY-MM-DD`.

Backups land in `artifacts/<host>/<backup_id>/` (gitignored): the ISO and
`info.json` (boot mode, disk size, services, hardware vendor).

## ReaR configuration (`playbooks/templates/local.conf.j2`)

| Setting | Why |
|---|---|
| `OUTPUT=ISO`, `BACKUP=NETFS`, `BACKUP_URL=iso:///backup` | Rescue system and backup in one ISO. `file://` is refused on the root filesystem, and on a typical cloud server that is the only writable disk |
| `ISO_FILE_SIZE_LIMIT=0` | Allows a backup archive over 2 GiB in the ISO. ReaR builds it with `xorrisofs -iso-level 3`, which handles large files |
| `BACKUP_PROG_EXCLUDE` | `rear_exclude` + `rear_exclude_extra` |
| `EXCLUDE_MOUNTPOINTS`, `EXCLUDE_COMPONENTS` | Other disks are neither backed up nor recreated. Without this, recovery waits for disks the VM doesn't have |
| `ISO_DEFAULT=automatic`, `ISO_RECOVER_MODE=unattended` | The ISO recovers and reboots without input |
| `KERNEL_CMDLINE+=noip` | The rescue system skips network setup; it has nothing to download |
| `LIBS+=libsystemd-shared` | systemd 255 keeps this library where ReaR doesn't look |
| `POST_RECOVERY_SCRIPT` | `post-recovery.sh` replaces the cloud provider's MAC-bound netplan with DHCP and disables cloud-init, so the copy has network on first boot. It does nothing when restoring onto the same platform as the source |

## Limits

- The whole backup lives inside the ISO, so the ISO is as large as the
  server's data (compressed) and needs that much free space on the server
  while it is built.
- Unattended ISO recovery in ReaR 2.7 is reliable on BIOS, less so on UEFI.
  `info.json` records the server's boot mode.
- The ISO contains every file and secret on the server. Store it accordingly;
  `artifacts/` is gitignored.
