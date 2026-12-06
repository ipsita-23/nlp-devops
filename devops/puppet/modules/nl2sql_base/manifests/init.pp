class nl2sql_base {
  package { ['chrony', 'ufw']:
    ensure => installed,
  }

  service { 'chrony':
    ensure  => running,
    enable  => true,
    require => Package['chrony'],
  }

  file { '/opt/nl2sql/bin':
    ensure => directory,
    owner  => 'root',
    group  => 'root',
    mode   => '0755',
  }

  file { '/opt/nl2sql/bin/converge':
    ensure => file,
    source => 'puppet:///modules/nl2sql_base/converge',
    mode   => '0755',
  }

  file { ['/etc/systemd/system/nl2sql-converge.service', '/etc/systemd/system/nl2sql-converge.timer']:
    ensure => file,
    mode   => '0644',
    notify => Exec['reload-nl2sql-converge'],
  }

  File['/etc/systemd/system/nl2sql-converge.service'] {
    source => 'puppet:///modules/nl2sql_base/nl2sql-converge.service',
  }

  File['/etc/systemd/system/nl2sql-converge.timer'] {
    source => 'puppet:///modules/nl2sql_base/nl2sql-converge.timer',
  }

  exec { 'reload-nl2sql-converge':
    command     => '/usr/bin/systemctl daemon-reload',
    refreshonly => true,
  }

  service { 'nl2sql-converge.timer':
    ensure  => running,
    enable  => true,
    require => [Exec['reload-nl2sql-converge'], File['/opt/nl2sql/bin/converge']],
  }
}
