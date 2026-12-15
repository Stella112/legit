# DEPLOY
The key `legit-deployer` is in `~/legit-keys` on the build server. Only the owner runs these, and gnokey asks for the password.

    bash ~/legit-work/deploy/deploy.sh onyx       # core goes to core/v2
    bash ~/legit-work/demo/seed.sh onyx           # sample data, resumable

    bash ~/legit-work/deploy/deploy.sh mainnet    # asks you to type "deploy mainnet"
    bash ~/legit-work/demo/seed.sh mainnet

Both scripts skip what is already done, so they can be re-run after a failure.

Cost, measured on a local chain: 26.3 GNOT to deploy all 7 packages, mostly a storage deposit of 100 ugnot per byte. On Onyx 2 of them already exist, so about 21.5. The seed moves about 27.5 GNOT to demo keys, which spend part of it and keep the rest.

GPAS reviews each package after deploy. On Onyx look it up at https://gpas.latest.testnets.gno.land and wait for "passed" before seeding.

`demo/rehearse-local.sh` runs both scripts on a private chain with throwaway keys.

`demo/addresses.txt` holds the GnoSwap router's address and swap/v1's address, from `chain.PackageAddress`. They are the same on every network.
