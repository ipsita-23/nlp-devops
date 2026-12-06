class nl2sql_app {
  $release = $facts['nl2sql_release']
  if $release !~ /^[0-9a-f]{40}$/ {
    fail('Set the nl2sql_release fact to the full staged commit SHA.')
  }

  $root = "/opt/nl2sql/releases/${release}"

  package { ['ca-certificates', 'curl', 'python3-venv', 'sqlite3', 'xz-utils']:
    ensure => installed,
  }

  group { 'nl2sql':
    ensure => present,
    system => true,
  }

  user { 'nl2sql':
    ensure  => present,
    system  => true,
    gid     => 'nl2sql',
    home    => '/opt/nl2sql/shared',
    shell   => '/usr/sbin/nologin',
    require => Group['nl2sql'],
  }

  file { '/opt/nl2sql/releases':
    ensure => directory,
    mode   => '0755',
  }

  file { ['/opt/nl2sql/shared', '/opt/nl2sql/backups']:
    ensure  => directory,
    owner   => 'nl2sql',
    group   => 'nl2sql',
    mode    => '0750',
    require => User['nl2sql'],
  }

  file { ['/opt/nl2sql/bin/build-release', '/opt/nl2sql/bin/backup-db']:
    ensure  => file,
    mode    => '0755',
    require => Class['nl2sql_base'],
  }

  File['/opt/nl2sql/bin/build-release'] {
    source => 'puppet:///modules/nl2sql_app/build-release',
  }

  File['/opt/nl2sql/bin/backup-db'] {
    source => 'puppet:///modules/nl2sql_app/backup-db',
  }

  exec { 'build-nl2sql-release':
    command     => "/opt/nl2sql/bin/build-release ${release}",
    creates     => "${root}/.built",
    timeout     => 1800,
    logoutput   => on_failure,
    require     => [File['/opt/nl2sql/bin/build-release', '/opt/nl2sql/releases', '/opt/nl2sql/shared'],
                    Package['ca-certificates', 'curl', 'python3-venv', 'xz-utils']],
  }

  exec { 'seed-nl2sql-database':
    command => "/opt/nl2sql/bin/build-release ${release} seed",
    creates => '/opt/nl2sql/shared/academic.db',
    require => Exec['build-nl2sql-release'],
  }

  file { '/opt/nl2sql/shared/academic.db':
    owner   => 'nl2sql',
    group   => 'nl2sql',
    mode    => '0640',
    require => Exec['seed-nl2sql-database'],
  }

  exec { 'activate-nl2sql-release':
    command => ['/bin/sh', '-ec',
      'ln -sfn "$1" /opt/nl2sql/current.next && mv -Tf /opt/nl2sql/current.next /opt/nl2sql/current',
      'activate-nl2sql-release', $root],
    unless  => [['/bin/sh', '-c', 'test "$(readlink /opt/nl2sql/current)" = "$1"',
      'activate-nl2sql-release', $root]],
    require => File['/opt/nl2sql/shared/academic.db'],
    notify  => Service['nl2sql'],
  }

  file { ['/etc/systemd/system/nl2sql.service',
          '/etc/systemd/system/nl2sql-backup.service',
          '/etc/systemd/system/nl2sql-backup.timer']:
    ensure => file,
    mode   => '0644',
    notify => Exec['reload-nl2sql-units'],
  }

  File['/etc/systemd/system/nl2sql.service'] {
    source => 'puppet:///modules/nl2sql_app/nl2sql.service',
  }

  File['/etc/systemd/system/nl2sql-backup.service'] {
    source => 'puppet:///modules/nl2sql_app/nl2sql-backup.service',
  }

  File['/etc/systemd/system/nl2sql-backup.timer'] {
    source => 'puppet:///modules/nl2sql_app/nl2sql-backup.timer',
  }

  exec { 'reload-nl2sql-units':
    command     => '/usr/bin/systemctl daemon-reload',
    refreshonly => true,
  }

  service { 'nl2sql':
    ensure    => running,
    enable    => true,
    require   => Exec['reload-nl2sql-units', 'activate-nl2sql-release'],
    subscribe => File['/etc/systemd/system/nl2sql.service'],
  }

  service { 'nl2sql-backup.timer':
    ensure  => running,
    enable  => true,
    require => [Exec['reload-nl2sql-units'], Package['sqlite3'],
                File['/opt/nl2sql/bin/backup-db', '/opt/nl2sql/backups', '/opt/nl2sql/shared/academic.db']],
  }
}
