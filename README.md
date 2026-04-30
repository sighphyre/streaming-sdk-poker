Roll it up (optional, if you want a manual archive step):

``` sh
git archive -o streaming-test.tar.gz HEAD
```

Yeet it at EC2 (manual path):

``` sh
scp streaming-test.tar.gz ec2-user@16.170.201.167:~/workspace/

```

Preferred flow: one-shot SSH deploy that survives disconnect

Set env vars locally and run:

``` sh
export UNLEASH_URL="http://localhost:4242/api"
export UNLEASH_API_KEY="<client-token>"
export DOTNET_TARGET_BACKUP_FILE="/full/path/to/dotnet-backup-file"
export JAVA_TARGET_BACKUP_FILE="/full/path/to/java-backup-file"
export NODE_TARGET_BACKUP_FILE="/full/path/to/node-backup-file"

./deploy_remote.sh ec2-user@16.170.201.167
```

This script does all of the following over SSH/SCP:

- creates the git archive from current HEAD
- copies archive and installer to the remote machine
- installs dependencies into a venv
- writes runtime env vars on the remote machine
- starts all processes using nohup and PID files

Manual flow (if needed):

``` sh
ssh ec2-user@16.170.201.167
cd ~/workspace
bash install.sh
```

Optional: pass custom archive path and target directory:

``` sh
bash install.sh streaming-test.tar.gz app
```

You'll need to set the following env vars:

UNLEASH_URL (standard Unleash/Edge url as required by SDKs, typically of the form http://localhost:4242/api)
UNLEASH_API_KEY (client token)
DOTNET_TARGET_BACKUP_FILE (the full path to the .NET SDK backup file, only used by the watcher code)
JAVA_TARGET_BACKUP_FILE (the full path to the Java SDK backup file, only used by the watcher code)
NODE_TARGET_BACKUP_FILE (the full path to the Node SDK backup file, only used by the watcher code)

Then run the streaming tester plus scaffolds:

``` sh
nohup dotnet run --project dotnet-scaffold/dotnet-scaffold.csproj > dotnet.log 2>&1 &
nohup mvn -q -f java-scaffold/pom.xml compile exec:java > java.log 2>&1 &
nohup node node-scaffold/index.js > node.log 2>&1 &
nohup python3 main.py > python.log 2>&1 &
```

Check status later (for example, 3 days later):

``` sh
ssh ec2-user@16.170.201.167 'cd ~/workspace/app && ps -fp "$(cat dotnet.pid)" && ps -fp "$(cat java.pid)" && ps -fp "$(cat node.pid)" && ps -fp "$(cat python.pid)"'
ssh ec2-user@16.170.201.167 'cd ~/workspace/app && tail -n 100 dotnet.log'
ssh ec2-user@16.170.201.167 'cd ~/workspace/app && tail -n 100 java.log'
ssh ec2-user@16.170.201.167 'cd ~/workspace/app && tail -n 100 node.log'
ssh ec2-user@16.170.201.167 'cd ~/workspace/app && tail -n 100 python.log'
```

Harvest results locally (copy remote out directory to this machine):

``` sh
./harvest_out.sh ec2-user@16.170.201.167
```

Optional: custom remote root/app dir and local destination root:

``` sh
./harvest_out.sh ec2-user@16.170.201.167 workspace app ./harvest
```



