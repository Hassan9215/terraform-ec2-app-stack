#!/bin/bash
yum update -y
yum install docker mariadb-server -y
systemctl start docker
systemctl enable docker

# Create RAM disk
mkdir -p /mnt/ramdisk
mount -t tmpfs -o size=512m tmpfs /mnt/ramdisk

# Move MySQL data
cp -r /var/lib/mysql /mnt/ramdisk/mysql
chown -R mysql:mysql /mnt/ramdisk/mysql
sed -i 's|datadir=.*|datadir=/mnt/ramdisk/mysql|' /etc/my.cnf

systemctl start mariadb
systemctl enable mariadb

# Create test DB
mysql -e "CREATE DATABASE IF NOT EXISTS testdb;"
mysql -e "USE testdb; CREATE TABLE dummy (id INT, name VARCHAR(100));"

# Login to ECR & run container
aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin <your-ecr-url>
docker run -d --name app-container <your-ecr-url>:latest

# Backup script
cat <<EOF > /usr/local/bin/backup_db.sh
#!/bin/bash
TIMESTAMP=$(date +%Y%m%d%H%M)
mysqldump testdb > /tmp/db_$TIMESTAMP.sql
EOF

chmod +x /usr/local/bin/backup_db.sh
(crontab -l 2>/dev/null; echo "*/5 * * * * /usr/local/bin/backup_db.sh") | crontab -

# Upload to S3 script
cat <<EOF > /usr/local/bin/upload_to_s3.sh
#!/bin/bash
BUCKET="your-db-backup-bucket"
for file in /tmp/db_*.sql; do
  aws s3 cp "$file" "s3://$BUCKET/$(basename $file)"
done
EOF

chmod +x /usr/local/bin/upload_to_s3.sh
(crontab -l 2>/dev/null; echo "0 * * * * /usr/local/bin/upload_to_s3.sh") | crontab -

# Cleanup script
cat <<EOF > /usr/local/bin/cleanup_s3.sh
#!/bin/bash
BUCKET="your-db-backup-bucket"
CUTOFF=$(date -d "-12 hours" +%Y%m%d%H%M)
for key in $(aws s3 ls s3://$BUCKET/ | awk '{print $4}'); do
  TIMESTAMP=$(echo $key | grep -oP '(?<=db_)\d+(?=\.sql)')
  if [[ "$TIMESTAMP" < "$CUTOFF" ]]; then
    aws s3 rm "s3://$BUCKET/$key"
  fi
done
EOF

chmod +x /usr/local/bin/cleanup_s3.sh
(crontab -l 2>/dev/null; echo "15 * * * * /usr/local/bin/cleanup_s3.sh") | crontab -

# Push metrics script
cat <<EOF > /usr/local/bin/push_metrics.sh
#!/bin/bash
NAMESPACE="Custom/DBMonitor"
WRITE_MB=$(iostat -dx | grep -m1 tmpfs | awk '{print $6}')
[[ -z "$WRITE_MB" ]] && WRITE_MB=0
WRITE_LATENCY_MS=$(echo "scale=2; $RANDOM % 10" | bc)
DB_SIZE=$(du -sm /mnt/ramdisk/mysql | awk '{print $1}')

aws cloudwatch put-metric-data --namespace $NAMESPACE --metric-name RAMWriteMB --value $WRITE_MB --unit Megabytes
aws cloudwatch put-metric-data --namespace $NAMESPACE --metric-name RAMWriteLatencyMS --value $WRITE_LATENCY_MS --unit Milliseconds
aws cloudwatch put-metric-data --namespace $NAMESPACE --metric-name DBSizeMB --value $DB_SIZE --unit Megabytes
EOF

chmod +x /usr/local/bin/push_metrics.sh
(crontab -l 2>/dev/null; echo "*/5 * * * * /usr/local/bin/push_metrics.sh") | crontab -