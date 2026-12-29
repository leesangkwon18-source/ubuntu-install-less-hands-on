# Reinstall Ubuntu on a home computer with less hands-on work

**📖 Full guide on my homepage (Korean): [k9withpol.com](https://k9withpol.com/board/post/20261227143606-f08b33)**
Your browser's translate function can turn it into English.

**You do 14 small things. The installer screen needs only four clicks, and all of them are about the disk or the final restart.** Language, keyboard, user, password and time zone come from an answer file that you put on the USB beforehand.

I am not a developer. I installed Ubuntu 26.04.1 LTS Desktop twice on the same old computer, an HP ProOne 600 G2 all-in-one. The first time I answered every screen and typed every command by hand, and it took all night. The second time I used an answer file. This guide is the second way. An AI assistant (Claude) helped me prepare it and write it.

> **⚠ Installing Ubuntu this way erases the whole disk. It cannot be undone.** Less work does not mean less risk. Finish the backup in step 1, and open it again, before you go on.

| | First time (October 2026) | This time (December 2026) |
|---|---|---|
| How | Chose everything on screen | Answer file on the USB. I chose only the disk |
| Clicks on the installer screen | Not recorded | 4 |
| Commands right after installing | Typed by hand. I could not copy and paste | One line, plus one more for updates and server settings |
| Copying Ubuntu to the disk | 17 minutes | About 20 minutes, up to the first login |
| That day | 00:31 to 09:26 | About 1 hour |

The one hour does not include making the USB (about 33 minutes), the backup, or practising in a virtual machine first. I have no record of the total preparation time.

![Diagram of what you do and what the computer does, before, during and after installing](images/you-and-the-computer.png)

> **Read this first: what I have not tested.** My own files worked on the real HP. The three files here are cleaned-up versions for other people. They did a full install **in a virtual machine**, but **not** on a real computer yet. Try them first on a computer you can afford to erase. Details are in [What I tested](#what-i-tested).

## Contents

- [The 14 things you do](#the-14-things-you-do)
- [What you need](#what-you-need)
- [Step 1. Back up](#step-1-back-up)
- [Step 2. Make the USB](#step-2-make-the-usb)
- [Step 3. Boot from the USB](#step-3-boot-from-the-usb)
- [Step 4. Install](#step-4-install)
- [Step 5. Run one line](#step-5-run-one-line)
- [Step 6. Log in from another computer](#step-6-log-in-from-another-computer)
- [Step 7. Keep it running](#step-7-keep-it-running)
- [When something goes wrong](#when-something-goes-wrong)
- [Questions and answers](#questions-and-answers)
- [Words used here](#words-used-here)
- [What I tested](#what-i-tested)

## The 14 things you do

| No. | When | What you do |
|---|---|---|
| 1 | Before | Back up to another device and open the backup again |
| 2 | Before | Format a USB stick as FAT32 |
| 3 | Before | Run `make_usb.ps1` and answer `y` if it found the right USB |
| 4 | Before | Choose a password for the new Ubuntu and type it twice |
| 5 | Install day | Unplug external disks and the network cable. Plug in the USB |
| 6 | Install day | Tap the boot menu key and choose the USB |
| 7 | Install day | Choose `Erase disk and install Ubuntu` |
| 8 | Install day | Leave `No encryption` selected and click `Next` |
| 9 | Install day | **Read the disk name**, then click `Install` |
| 10 | Install day | Click `Restart now`, remove the USB, press Enter |
| 11 | After | Log in |
| 12 | After | Plug the USB back in and run `sudo bash start.sh` |
| 13 | After | Plug in the network cable when the script asks |
| 14 | After | Remove the answer file from the USB |

Restoring your own files and websites is extra. It is different in every home.

![Diagram of the whole order in seven steps. The disk is erased at step 4](images/whole-order.png)

## What you need

- A computer to install on. **Everything on it will be erased, including Windows.**
- A Windows computer to make the USB. I used Windows 11.
- A USB stick, 16 GB or 32 GB. It will be erased too.
- An external disk for the backup.
- A keyboard, mouse, monitor and network cable.

**Write down the name and size of the internal disk now.** You need them in step 4. In Windows PowerShell:

```powershell
Get-Disk | Select-Object FriendlyName, BusType, @{n='GB';e={[int]($_.Size/1e9)}}
```

In Linux:

```bash
lsblk -d -o NAME,SIZE,MODEL,TRAN
```

This guide uses example names: `myuser` (your user), `my-server` (the computer) and `192.0.2.10` (its address). In my photos the internal disk is `TITAN256XP`. Yours will be different.

## Step 1. Back up

1. Copy your files to **another device**. Include photos, certificates, website folders, settings in `/etc`, and SSH keys in `~/.ssh`.
2. Eject the device, unplug it, and plug it in again. Otherwise the computer may read from its memory instead of the disk.
3. Compare the copy with the original, and open a few files yourself.

This only reads. Change the first two lines to your folders:

```powershell
$from = "$env:USERPROFILE\Documents"
$to   = "E:\backup\Documents"
$bad = 0; $all = 0
Get-ChildItem -LiteralPath $from -Recurse -File -Force | ForEach-Object {
  $all++
  $copy = Join-Path $to $_.FullName.Substring($from.Length)
  if (-not (Test-Path -LiteralPath $copy) -or (Get-FileHash -LiteralPath $_.FullName).Hash -ne (Get-FileHash -LiteralPath $copy).Hash) { $bad++; "Different: $($_.FullName)" }
}
"Files: $all, different: $bad"
```

You want `different: 0`.

> **This really happened to me.** Three backup files on my external disk were damaged. The copy gave no error. The disk had disconnected 17 times while copying, and I only found out by reading the files back and comparing them.

If you may want the old system back exactly as it was, also save a full disk image with [Clonezilla](https://clonezilla.org/).

> **In plain words:** Putting boxes on the truck is not the end of moving. Open them at the new place and count.

## Step 2. Make the USB

**2-1.** Unplug every other USB stick and external disk. In File Explorer, right-click the USB, choose `Format`, choose `FAT32`, and click `Start`. Windows may not offer FAT32 for sticks larger than 32 GB.

**2-2.** Download [make_usb.ps1](files/make_usb.ps1) to your Downloads folder. On GitHub, open the file and click the download button (`Download raw file`).

For a different language, keyboard or time zone, open it in Notepad and change this line near the top. The defaults are US English, US keyboard and UTC. You can also change them in Ubuntu later.

```powershell
$locale = 'en_US.UTF-8'; $layout = 'us'; $tz = 'Etc/UTC'
```

> **⚠ Be careful with scripts from the internet, including this one.** Ask someone you trust, or an AI, to check what it does first. It never formats a disk, and it stops if the USB is not empty.

**2-3.** Open PowerShell and paste these two lines:

```powershell
$f = "$env:USERPROFILE\Downloads\make_usb.ps1"
& ([scriptblock]::Create((Get-Content -Raw -Encoding UTF8 $f)))
```

**2-4.** Answer the questions.

| What you see | What to do |
|---|---|
| `Found USB: E: ... size ... GB` | Type `y` if the size matches your USB |
| `Downloading the ISO` | Wait. If it stops, run the two lines again to resume |
| `Copying to the USB` | Wait. No text for a long time is normal. Mine took 25 minutes |
| `Files: 951, different: 0` | Good. It goes on by itself |
| `User name` and `Computer name` | Press Enter to use `myuser` and `my-server` |
| `New password` | 8 or more letters and numbers. **Write it on paper** |
| `Enter passphrase` | A password for your SSH key. Optional: press Enter twice to skip |
| `ALL OK` | Done. Eject the USB and label it |

If you see `STOPPED:`, read the reason, fix it, and run the two lines again.

**What the script puts on the USB:** the Ubuntu installer, the answer file `autoinstall.yaml`, a boot menu entry, and `my_start/start.sh`. It also makes an SSH key on your Windows computer. The key file `my_server_key` stays there. Never give it to anyone.

### The answer file

![Diagram. Without the answer file the installer asks everything. With it, only the disk](images/answer-file.png)

You do not need to write this yourself. The script fills in the password hash and the key.

```yaml
autoinstall:
  version: 1
  interactive-sections:
    - storage
  locale: en_US.UTF-8
  keyboard:
    layout: us
  timezone: Etc/UTC
  source:
    id: ubuntu-desktop-minimal
  identity:
    realname: myuser
    username: myuser
    hostname: my-server
    password: 'PASSWORD_HASH_HERE'
  ssh:
    install-server: true
    allow-pw: false
    authorized-keys:
      - 'PUBLIC_KEY_LINE_HERE'
  storage:
    layout:
      name: direct
  late-commands:
    - sed -i 's/^GRUB_CMDLINE_LINUX_DEFAULT=.*/GRUB_CMDLINE_LINUX_DEFAULT="quiet splash nomodeset"/' /target/etc/default/grub
    - curtin in-target -- update-grub
    - sed -i 's/^ENABLED=.*/ENABLED=yes/' /target/etc/ufw/ufw.conf
  shutdown: poweroff
```

- **Do not remove `interactive-sections` and `- storage`.** They make the installer stop and ask before it erases. Without them it erases without asking, and with no disk named it may pick the largest one.
- `nomodeset` makes the screen simpler. Without it, my HP showed a doubled picture. If you have a good graphics card and the screen is fine, you may not want it.
- The last `sed` line turns the firewall on from the very first start.
- `PASSWORD_HASH_HERE` is a scrambled form of the password, not the password itself. Keep it private anyway.

> **In plain words:** You hand the installer an order slip instead of answering each question. Only the question "May I erase this disk?" is left for you.

## Step 3. Boot from the USB

![Diagram. Unplug the backup disk, network cable, phones and other USB sticks. Keep the install USB, keyboard, mouse and power](images/unplug-first.png)

Check with your eyes and your hand. I was sure my network cable was out. It was not.

Turn the computer on and tap the boot menu key two or three times a second. On my HP it is **F9**. On other computers it is often F12, Esc, F2 or F10. I have only tried the HP.

![HP boot menu. The row to choose is the second one, UEFI - USB Disk 2.0. The blue row is only where the mouse was. Grey blocks hide serial numbers](images/boot-menu.jpg)

Choose the row that says both **`UEFI`** and **`USB`**. Do not choose `Legacy - USB`. Then `INSTALL UBUNTU (asks before erasing)` starts by itself after 10 seconds.

## Step 4. Install

**You can still turn the power off safely until you click `Install`.** In my practice computer, nothing had been written to the disk before that.

**4-1. Choose `Erase disk and install Ubuntu` and click `Next`.** If an older Ubuntu is there, you may see two rows that start with `Erase`. Choose the one whose second word is **`disk`**. Read the words. Do not count rows.

![Photo of the real screen with four choices. Erase disk and install Ubuntu is the third](images/how-to-install.jpg)

**4-2. If it asks which disk,** choose by the name and size you wrote down. Mine has one disk, so I did not see this on the real computer. **If your backup disk is in the list, turn the power off, unplug it and start again from step 3.**

![Practice screen in a virtual machine. An internal disk and an external disk are both in the list](images/disk-list-practice.jpg)

**4-3. Leave `No encryption` selected and click `Next`.** An encrypted disk asks for a password at every start, which does not suit a server that must start alone. For a laptop you carry around, encryption may be the better choice. I did not try it.

![Photo of the encryption screen with No encryption selected](images/encryption.jpg)

**4-4. Stop and read. This is the last point where you can turn back.**

![Photo of the final check on the real computer. The disk name is next to Installation disk](images/final-check.jpg)

![The same screen in a virtual machine, easier to read. Install is the green button](images/final-check-practice.jpg)

- `Installation disk` must be the internal disk you wrote down.
- `Type of installation` must be `Erase disk and install Ubuntu`.
- Say it out loud: "I have a backup. The backup disk is unplugged. The disk name is right."

If all three are true, click **`Install`**. If not, click `Back` or turn the power off.

**4-5. Wait.** Mine took about 20 minutes. Do not turn it off, and do not touch the USB.

![Photo of the installer copying Ubuntu, with an orange progress bar at the bottom](images/installing.jpg)

**4-6. Click `Restart now`.**

![Photo of the finished screen. Restart now is the green button](images/installed.jpg)

**When this message appears, remove the USB and then press Enter.** Not before the message.

![Black screen saying: Please remove the installation medium, then press ENTER](images/remove-usb.jpg)

> **In plain words:** Just before the worker empties the room, they ask "Is this the right room?" Only the owner should answer that.

## Step 5. Run one line

1. Log in with the password you chose. **The network cable is still out.**
2. Plug the USB back in. Open it in the Files app and open the `my_start` folder.
3. Right-click an empty spot in the folder and choose `Open in Terminal`.
4. Type this and press Enter:

```bash
sudo bash start.sh
```

It asks for your password. Nothing shows while you type. That is normal.

![Terminal opened from inside the folder, with the command being typed. In my photo the folder has another name. The user name is hidden](images/terminal-in-folder.jpg)

When you see `>>> Plug in the network cable now`, plug it in. The script turns on the firewall first, then installs updates and the language packs, stops the computer from sleeping, and allows SSH from your home network with a key only. It can take 10 to 30 minutes. The screen may go dark after 5 minutes. The work continues, so just move the mouse and log in again.

It ends like this. Write the address down.

```text
ALL OK. Everything is done.
To log in from another computer:  user myuser   address 192.0.2.10
```

**If you chose a language other than English,** the screen is still in English at first, because an offline install cannot download language packs. The script adds them, and your language appears after a restart.

If it says `Restart once to finish the updates`, remove the USB and restart. While you are logged in on the screen, `sudo reboot` may refuse with `Operation inhibited`. This happened in my virtual machine. Save your work, then type `sudo systemctl reboot -i`. If it says `STOP`, read the reason and run the same line again. That is safe.

You can check the firewall with `sudo ufw status verbose`:

![Firewall status. It shows active, and deny for incoming connections](images/firewall-on.jpg)

**Then remove the answer file from the USB.** It holds the password hash, and the USB can erase another computer. On Windows, plug in the USB, run this and answer `y`:

```powershell
$f = "$env:USERPROFILE\Downloads\make_usb.ps1"
& ([scriptblock]::Create((Get-Content -Raw -Encoding UTF8 $f))) -Undo
```

It becomes a normal Ubuntu install USB again.

> **In plain words:** Put a lock on the new house first, then open the road to it.

## Step 6. Log in from another computer

From now on you can copy and paste commands. In PowerShell, with your own address:

```powershell
ssh -i "$env:USERPROFILE\.ssh\my_server_key" myuser@192.0.2.10
```

Type `yes` the first time. Type `exit` to leave.

Now make sure a password alone does **not** work. `Permission denied (publickey)` is the result you want:

```powershell
ssh -o PubkeyAuthentication=no -o PreferredAuthentications=password myuser@192.0.2.10
```

- `Connection timed out`: check the address with `hostname -I` on the server. Your router may have given it a new one.
- `REMOTE HOST IDENTIFICATION HAS CHANGED`: normal if **you** just reinstalled it. Run `ssh-keygen -R 192.0.2.10` and try again. If you did not reinstall, stop and find out why.

The script does not open SSH to the internet. To get in from outside, set up a VPN such as WireGuard. This guide does not cover that.

## Step 7. Keep it running

- **Restore one thing at a time.** Unpack the backup into an empty folder, compare it, then move it into place. Count your files or posts. "It opens" is not the same as "nothing is missing".
- **Restart and do not log in.** Your website should still open from another device.
- **Power cuts.** My HP was set to stay off after a power cut. Look for a setting such as `After Power Loss` or `AC Recovery` in the computer's own setup screen (F10 on HP). I changed mine to `Previous State`, but I have not been through a real power cut since. Do not test it by pulling the plug.
- **Keep the old backup for at least a month.** Missing files are often noticed days later.

## When something goes wrong

| What happened | Why | What to do |
|---|---|---|
| The old system started instead of the USB | The key was pressed too late | Turn it off and try again |
| `Installation failed` | In my practice, a wrong disk serial number in the answer file. This version has none | Take a photo, turn it off, make the USB again |
| The screen is doubled or faint after installing | The graphics driver did not suit my computer | Do not reinstall. Add `nomodeset` (below) |
| `No such file or directory` | The terminal is in another folder | Open the terminal from inside `my_start` |
| `Operation inhibited` when shutting down | Someone is logged in on the screen | Use the power button on the screen |
| Endless `SQUASHFS error` lines | The USB was removed while it was still in use | Hold the power button for 10 seconds, then start without the USB |
| The external disk keeps disconnecting | Often a loose plug | Push it in firmly, do not touch it, and compare the files again |

![Photo of a screen full of SQUASHFS errors after the USB was removed too early](images/usb-removed-too-early.jpg)

**Adding `nomodeset` by hand.** The first line keeps a copy of the old setting.

```bash
sudo cp /etc/default/grub /etc/default/grub.before-nomodeset
sudo sed -i 's/^GRUB_CMDLINE_LINUX_DEFAULT=.*/GRUB_CMDLINE_LINUX_DEFAULT="quiet splash nomodeset"/' /etc/default/grub
sudo update-grub
```

If you cannot see well enough to type, start the USB with `Ubuntu (safe graphics)`. The first time, this problem cost me almost two hours. The second time the answer file had already set it.

## Questions and answers

**Can it install with no questions at all?**
Yes, if you remove the two `interactive-sections` lines and name the disk by its serial number. It worked in a virtual machine in about 10 minutes. I did not do it on the real computer, because then simply booting from the USB erases the disk. I want a person to look at that moment.

**Does putting the answer file on the USB erase anything?**
No. It is a small text file. Things start only when you boot a computer from that USB, and even then it asks before erasing.

**Which password goes in the answer file?**
A new one that you choose for the new Ubuntu. You use the same one to log in and for `sudo`. It is not your Wi-Fi, email or Windows password.

**Why unplug the external disk?**
It appears in the same list as the internal disk. If it is not plugged in, a wrong click cannot erase your backup.

**I copied everything to an external disk. Can I erase now?**
Not yet. Unplug it, plug it in again, compare the files and open a few. Three of mine were damaged without any error.

**What is a SHA-256?**
A 64-character number calculated from everything in a file. If one letter changes, the number changes completely. The script uses it to check that your download is the real Ubuntu file.

**Can I use another Ubuntu version?**
Not without changes. The file name and SHA-256 in the script are for 26.04.1.

**Can I use the USB on another computer?**
It should work, and it will erase that computer too. The user name and password will be the same. I have not tried a second computer.

**Should I practise first?**
If you change the answer file, yes, in a virtual machine. Practice found three of my mistakes. It cannot show problems with real graphics or network hardware.

**What was hardest the first time?**
Installing to an old external disk, which I gave up on after more than an hour and a half, and the doubled screen. This time I used the internal disk and set `nomodeset` in advance.

**Must it stay on all day?**
Only if other people or devices need it at any time. While it is off, its website and automatic backups stop too.

## Words used here

| Word | Plain meaning |
|---|---|
| Answer file (`autoinstall.yaml`) | A text file with the answers the installer would ask for |
| Boot | Start the computer. The boot menu chooses which device to start from |
| Firewall (`ufw`) | A doorkeeper that lets in only what you allow |
| Hash | A scrambled result that cannot easily be turned back |
| ISO | One file that holds the whole installer |
| LTS | A version that gets fixes for a long time |
| `nomodeset` | A start option for a simple screen without the special graphics driver |
| Script | A file with several commands, run in order |
| Server | Any computer left on so other devices can use it |
| SSH | A safe way to log in to another computer and type commands |
| `sudo` | "Do this as administrator" |
| Terminal, PowerShell | Windows for typing commands, on Ubuntu and on Windows |
| UEFI, Legacy | The newer and older ways a computer starts |

## What I tested

| File | Tested | Not tested |
|---|---|---|
| [make_usb.ps1](files/make_usb.ps1) | Run to the end on Windows 11 with an empty folder in place of a USB. All 951 files matched, a short password was refused, and `-Undo` restored the original menu. In the Korean version, 60 random password hashes also matched `openssl`. **The files it made, copied to a virtual USB, started the installer in a virtual machine** | Finding a real USB, a fresh download, booting from a real USB it makes |
| [autoinstall.yaml](files/autoinstall.yaml) | The YAML is valid. It is my real answer file without the disk serial number, with example names, and with US settings instead of Korean ones. **In a virtual machine it installed to the end. It asked only about the disk. Nothing was written before `Install`. A second disk that was plugged in was not written to** | A full install on a real computer |
| [start.sh](files/start.sh) | **Run to `ALL OK` on the new Ubuntu in the virtual machine. After that, SSH worked with the key and was refused without it.** With US English the language step was skipped, because English is already there. That step was tested only in the Korean version, on an Ubuntu that was already updated. The Korean version was also run a second time on the same machine without trouble | Running it on a real computer. Adding a language on a freshly installed Ubuntu |

My original files did a complete install on the real HP on December 27, 2026. I do not know how these work on other brands.

**Official guides:** [Install Ubuntu Desktop](https://ubuntu.com/tutorials/install-ubuntu-desktop), [Introduction to autoinstall](https://canonical-subiquity.readthedocs-hosted.com/en/latest/intro-to-autoinstall.html), [Autoinstall reference](https://canonical-subiquity.readthedocs-hosted.com/en/latest/reference/autoinstall-reference.html)
