# Secure 2-VM Network on AWS (Jump Box)

A small lab where a Windows jump box sits in a public subnet and a Linux server sits in a private subnet. I built it by hand in the AWS console first, then automated the same design with Terraform.

- Region: `ap-southeast-2` (Sydney)
- Cloud: AWS (approved by TSWorks in place of Azure)
- Tools: AWS Console, AWS CLI, Terraform

## Architecture

```
Laptop (my public IP only)
   |  RDP, TCP 3389
   v
+--------------------- VPC 10.0.0.0/16 (vpc-jumpbox-lab) ---------------------+
|                                                                              |
|  Public subnet 10.0.1.0/24             Private subnet 10.0.2.0/24            |
|  route: 0.0.0.0/0 -> Internet Gateway  route: local only                     |
|                                                                              |
|  VM1 Windows (public IP)   --SSH, TCP 22-->   VM2 Linux (no public IP)       |
|  vm1-jumpbox-sg                              vm2-private-sg                  |
+------------------------------------------------------------------------------+
```

| Connection | Port | Allowed from |
|---|---|---|
| Laptop to VM1 | RDP 3389 | My public IP `/32` only |
| VM1 to VM2 | SSH 22 | VM1's security group only |
| Laptop to VM2 | SSH 22 | Not reachable (no public IP, no route) |

## What Terraform creates (12 resources)

1 VPC, 1 Internet Gateway, 2 subnets, 2 route tables, 2 route table associations, 2 security groups, 2 EC2 instances.

## Design decisions

**Why two subnets?**
VM1 must be reachable from the internet and VM2 must not. Separate subnets let each one have its own route table, so only VM1's subnet has a route to the internet.

**What makes the public subnet public?**
Its route table. A subnet is public only when its route table sends `0.0.0.0/0` to the Internet Gateway. The name does not matter. If I removed that route, VM1 could no longer be reached over RDP and would lose internet access.

**Why does VM2 have no public IP?**
A public IP makes a server reachable from the internet. VM2 is the private server, so with no public IP and no internet route nobody outside can reach it directly, even if a security rule were set wrong. Only VM1 can reach it.

**Why does VM2's rule use VM1's security group instead of an IP?**
If the rule used an IP address, it would break whenever VM1's address changed. Using the security group means the rule always applies to whatever instance is in VM1's group.

**Why `/32` on the RDP rule?**
`/32` is exactly one address, my own. A wider range would let more people try to connect, and `0.0.0.0/0` would open RDP to the whole internet.

**Why no NAT gateway?**
A NAT gateway lets private servers reach the internet, but it costs money every hour. VM2 does not need the internet in this lab, and leaving it out keeps VM2 fully isolated.

## Running the Terraform

Needs the AWS CLI configured (`aws configure`), Terraform installed, and two EC2 key pairs created in the console.

```
copy terraform.tfvars.example terraform.tfvars
terraform init
terraform validate
terraform plan
terraform apply
terraform destroy
```

Edit `terraform.tfvars` first: set `my_ip_cidr` to your public IP followed by `/32` (`curl.exe https://checkip.amazonaws.com` shows it) and the two key pair names. `plan` should end with `Plan: 12 to add`.

## Test results

Screenshots are in the `screenshots/` folder.

1. Laptop to VM1 over RDP: worked (`09-rdp-vm1`).
2. VM1 to VM2 over SSH on the private IP: worked (`10-ssh-vm1-to-vm2`).
3. Laptop to VM2 over SSH: timed out, as required (`11-laptop-to-vm2-fails`).
4. VM2 has no public IPv4 address (`13-instances-running`).

## Cleanup

I terminated the instances, then deleted the security groups, subnets, route tables, Internet Gateway and VPC in that order, because AWS will not delete anything another resource still uses. I repeated the run with `terraform destroy` (12 destroyed). Only the default VPC was left both times (`14-instances-terminated`, `15-vpc-gone`, `16-clean-ec2`, `20-tf-destroy`).

## Issues and fixes

| Issue | Cause | Fix |
|---|---|---|
| Azure for Students unavailable | My college email was deactivated after graduation | TSWorks approved AWS for the same design |
| Security group creation failed | AWS does not allow names starting with `sg-` (reserved for IDs) | Renamed to `vm1-jumpbox-sg` and `vm2-private-sg`, also in Terraform |
| RDP timed out (error `0x204`) | My ISP changed my public IP, so the `/32` rule no longer matched | Checked the new IP and updated the rule |

## Limitations

- I copied VM2's private key onto VM1 for the lab. A real setup would use SSH agent forwarding or Session Manager so keys never sit on the jump box.
- The Terraform IAM user had `AdministratorAccess` for simplicity. A team would use a narrower policy.
- Security groups were the only network control. I left the default network ACLs unchanged.
- VM2 has no internet access, so it cannot download updates.
- My home IP changes, so the RDP rule has to be updated when it does.

## Screenshots

### Network

![VPC vpc-jumpbox-lab (10.0.0.0/16)](screenshots/01-vpc.jpg)

![Subnets list, names and status](screenshots/02c-subnets-list-left.png)

![Subnets list, CIDRs and zone](screenshots/02d-subnets-list-right.png)

![Internet Gateway attached to the VPC](screenshots/03-igw.jpg)

### Routing

![Routes of rt-public](screenshots/04b-rt-public-routes.jpg)

![subnet-public-vm1 uses rt-public](screenshots/04a-rt-public.png)

![subnet-private-vm2 uses rt-private (local route only)](screenshots/04b-rt-private.png)

### Security groups

![Security groups created in the lab VPC](screenshots/05-security-groups.png)

![vm1-jumpbox-sg inbound rule (RDP from my IP)](screenshots/05-sg-vm1.png)

![vm2-private-sg inbound rule (SSH from VM1's group)](screenshots/06-sg-vm2.png)

### Key pairs and instances

![Key pairs](screenshots/07-keypairs.png)

![Instances running](screenshots/08-instances.png)

![VM1 has a public IP, VM2 has none](screenshots/13-instances-running.png)

### Connectivity tests

![RDP into VM1](screenshots/09-rdp-vm1.png)

![SSH from VM1 to VM2](screenshots/10-ssh-vm1-to-vm2.png)

![SSH from my laptop to VM2 times out](screenshots/11-laptop-to-vm2-fails.png)

### Terraform

![terraform plan: 12 to add](screenshots/17-tf-plan.png)

![terraform apply complete](screenshots/18-tf-apply.png)

![Instances created by Terraform](screenshots/19-tf-instances.png)

![Security groups created by Terraform](screenshots/19b-tf-network.png)

![terraform destroy: 12 destroyed](screenshots/20-tf-destroy.png)

### Cleanup (manual build)

![Instances terminated](screenshots/14-instances-terminated.png)

![Lab VPC deleted](screenshots/15-vpc-gone.png)

![EC2 dashboard after cleanup](screenshots/16-clean-ec2.png)

## Files

```
main.tf
terraform.tfvars.example
.terraform.lock.hcl
.gitignore
README.md
screenshots/
```

Not committed on purpose: `terraform.tfvars`, `*.tfstate`, `.terraform/`, `*.pem`, `*.csv`.