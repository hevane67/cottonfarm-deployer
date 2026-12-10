# cottonfarm-deployer

a small script that keeps trying to deploy an oci ampere a1 flex instance until oracle capacity becomes available.

it automatically checks all three frankfurt domains and retries when oci runs out of capacity. runs entirely on github actions.

if you want to use this script, fork repository and create an oci api key and set up your networking then add these github actions repository secrets:
  - `OCI_USER`
  - `OCI_TENANCY`
  - `OCI_FINGERPRINT`
  - `OCI_REGION`
  - `OCI_KEY_CONTENT`
  - `SSH_PUBLIC_KEY`
  - `OCI_SUBNET_ID`
  - `OCI_IMAGE_ID`
  - `GH_PAT`

after that run github actions workflow. it will automatically retry until it claims the instance.

default configuration: 2 ocpus, 12 gb ram, 50 gb boot volume, made for frankfurt region.


vibecoded with chat skibidi.
