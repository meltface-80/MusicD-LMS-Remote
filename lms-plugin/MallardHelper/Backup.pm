package Plugins::MallardHelper::Backup;

# BACKUP AND RESTORE, IN THE PLUGIN (bug-list item 70, Step 5; lib/backup.js, item 41): ONE JSON file per backup, in the
# SERVER'S OWN FORMAT ({ app, format 1, version, kind, made, files, folders }) so a backup moves either way between a
# server and the plugin — kept in <prefs>/plugin/mallard-backups/ (prefs, as the store and the covers: never the cache).
# `files` are the server's state files by name, here the store's documents (lib/pluginstore.js DOCS, in backup.js's STATE
# list) and the covers' index (ArtStore's index.json as cache/albumart.json); `folders.artwork` the covers themselves.
# Ten of manual, scheduled and uploaded together, three "before" apart. A restore writes a "before" backup first, then
# each document (the settings WITHOUT the server's own secrets — never in the store), then the covers; refused while a
# server mirrors the store (it restores then). The schedule (backupSchedule in the settings) as the server's; the day of
# the last scheduled one in the plugin's own "backup-state" document. The rules are pure (scheduleOf, due, order,
# toDrop, plan): lib/plugin-parity-smart.test.js holds them to the server's.

use strict;
use Plugins::MallardHelper::Nested;
use utf8;
use File::Spec::Functions qw(catdir catfile);
use JSON::XS ();
use MIME::Base64 ();
use POSIX ();
use Time::HiRes ();
use Plugins::MallardHelper::JS;
use Plugins::MallardHelper::BackupJob;

use constant KEEP => 10;
use constant KEEP_BEFORE => 3;
use constant APP => 'musicd-lms-remote';
our @STATE = ('lms-settings.json', 'favourites.json', 'album-edits.json', 'album-merges.json', 'live-playlists.json', 'labels-override.json',
	'radio-zones.json', 'plays.json', 'smart-picks.json', 'album-versions.json', 'cache/albumart.json',
	'home-picks.json', 'cache/labels-merges.json', 'cache/labels-cache.json', 'bookmarks.json', 'tags.json');   # lib/backup.js STATE: the move carries them
our %DOC = ('lms-settings.json' => 'settings', 'favourites.json' => 'favourites', 'album-edits.json' => 'album-edits', 'album-merges.json' => 'album-merges',
	'live-playlists.json' => 'live-playlists', 'labels-override.json' => 'labels-override', 'radio-zones.json' => 'radio-zones', 'plays.json' => 'plays',
	'smart-picks.json' => 'smart-picks', 'album-versions.json' => 'album-versions', 'home-picks.json' => 'home-picks',
	'cache/labels-merges.json' => 'labels-merges', 'cache/labels-cache.json' => 'labels-cache', 'bookmarks.json' => 'bookmarks', 'tags.json' => 'tags');
my @SECRET = qw(host port username password discogsToken fanartKey youtubeKey backupLast);   # lib/pluginstore.js KEEP: never in the store
my $ID_RE = qr/^mallard-backup-([0-9]{8}-[0-9]{6})(?:-([0-9]+))?-(manual|scheduled|uploaded|before)\z/;
my $json = JSON::XS->new->canonical;
my $log;

sub _isInt { my $v = shift; defined $v && !ref $v && Plugins::MallardHelper::JS::isNum($v) && $v == int($v) }

# The schedule from what is stored (lib/backup.js scheduleOf).
sub scheduleOf {
	my $o = ref $_[0] eq 'HASH' ? $_[0] : {};
	my $hour = _isInt($o->{hour}) && $o->{hour} >= 0 && $o->{hour} <= 23 ? 0 + $o->{hour} : 3;
	my %seen;   # the days made numbers LAST: a hash key turns a number into text
	my $days = ref $o->{days} eq 'ARRAY' ? [ map { 0 + $_ } sort { $a <=> $b } grep { !$seen{$_}++ } grep { _isInt($_) && $_ >= 0 && $_ <= 6 } @{ $o->{days} } ] : [0 .. 6];
	return { on => (Plugins::MallardHelper::JS::isBool($o->{on}) && ${ $o->{on} } ? \1 : \0), hour => $hour, days => $days };
}

sub _local { my @t = localtime(shift); { y => $t[5] + 1900, mo => $t[4] + 1, d => $t[3], h => $t[2], mi => $t[1], s => $t[0], wd => $t[6] } }
sub dayOf { my $t = _local(shift); sprintf '%04d-%02d-%02d', @$t{qw(y mo d)} }
sub stamp { my $t = _local(shift); sprintf '%04d%02d%02d-%02d%02d%02d', @$t{qw(y mo d h mi s)} }

# Whether a scheduled backup is due at [time] (seconds), the last made on day [last].
sub due {
	my ($schedule, $time, $last) = @_;
	my $s = scheduleOf($schedule);
	my $t = _local($time);
	return 0 unless ${ $s->{on} } && (grep { $_ == $t->{wd} } @{ $s->{days} }) && $t->{h} >= $s->{hour};
	return (defined $last && $last eq dayOf($time)) ? 0 : 1;
}

# Backups by id ([names] of files, [size] name → bytes): newest first, the server's list.
sub order {
	my ($names, $size) = @_;
	my @b;
	for my $n (@$names) {
		next unless $n =~ /^(.+)\.json\z/;
		my $id = $1;
		my ($s, $k, $kind) = $id =~ $ID_RE or next;
		push @b, { id => $id, kind => $kind, at => substr($s, 0, 4) . '-' . substr($s, 4, 2) . '-' . substr($s, 6, 2) . 'T' . substr($s, 9, 2) . ':' . substr($s, 11, 2) . ':' . substr($s, 13, 2),
			bytes => 0 + ($size->{$n} || 0), n => 0 + ($k || 0) };
	}
	@b = sort { $a->{at} eq $b->{at} ? ($b->{n} <=> $a->{n} || $a->{id} cmp $b->{id}) : ($a->{at} lt $b->{at} ? 1 : -1) } @b;   # last, the name: never the disk's order
	delete $_->{n} for @b;
	return \@b;
}

# The ids pruning drops from [list] (newest first): past ten ordinary ones, past three "before".
sub toDrop {
	my $list = shift;
	my @o = grep { $_->{kind} ne 'before' } @$list;
	my @b = grep { $_->{kind} eq 'before' } @$list;
	return [ map { $_->{id} } @o[KEEP .. $#o], @b[KEEP_BEFORE .. $#b] ];
}

# What a backup [body] puts back: (documents name → value, the covers' index or undef, cover files name → base64).
sub plan {
	my $body = shift;
	my %docs;
	for my $rel (@STATE) {
		next unless ref $body->{files} eq 'HASH' && exists $body->{files}{$rel} && $DOC{$rel};
		my $v = $body->{files}{$rel};
		if ($rel eq 'lms-settings.json' && ref $v eq 'HASH') { $v = {%$v}; delete @$v{@SECRET} }
		$docs{ $DOC{$rel} } = $v;
	}
	my $index = ref $body->{files} eq 'HASH' ? $body->{files}{'cache/albumart.json'} : undef;
	my $art = ref $body->{folders} eq 'HASH' && ref $body->{folders}{artwork} eq 'HASH' ? $body->{folders}{artwork} : {};
	my %files = map { ($_ => $art->{$_}) } grep { $_ ne 'index.json' && !/[\/\\]/ && !/^\./ && length } keys %$art;   # a name, never a path
	return (\%docs, $index, \%files);
}

# --- the files ---
sub dir { catdir(Slim::Utils::Prefs::dir(), 'plugin', 'mallard-backups') }
sub _art { Plugins::MallardHelper::ArtStore::dir() }

sub list {
	my $d = dir();
	opendir(my $dh, $d) or return [];
	my @names = grep { /\.json\z/ } readdir $dh;
	closedir $dh;
	return order(\@names, { map { ($_ => (-s catfile($d, $_)) || 0) } @names });
}
sub prune { my $d = dir(); unlink catfile($d, "$_.json") for @{ toDrop(list()) } }

sub fileOf { my $id = shift; return undef unless defined $id && !ref $id && $id =~ $ID_RE; my $p = catfile(dir(), "$id.json"); -f $p ? $p : undef }

sub _readJson { my $p = shift; open(my $fh, '<:raw', $p) or return undef; local $/; my $raw = <$fh>; close $fh; my $v = eval { JSON::XS->new->utf8->decode($raw) }; $v }

# A backup's head and the store's documents (the covers are laid in by snapshot, or by the helper program).
sub head {
	my $kind = shift;
	my %files;
	for my $rel (@STATE) {
		if ($DOC{$rel}) { my ($v, $rev) = Plugins::MallardHelper::Store::doc($DOC{$rel}); $files{$rel} = $v if $rev }
	}
	my @t = gmtime; my $ms = int((Time::HiRes::time() - int(Time::HiRes::time())) * 1000);
	return { app => APP, format => 1, version => Plugins::MallardHelper::Plugin::VERSION(), kind => $kind,
		made => sprintf('%04d-%02d-%02dT%02d:%02d:%02d.%03dZ', $t[5] + 1900, $t[4] + 1, @t[3, 2, 1, 0], $ms), files => \%files };
}

# The state as one backup object, made on Lyrion's thread (where the helper program can't run).
sub snapshot {
	my $kind = shift;
	my $body = head($kind);
	my %art;
	my $a = _art();
	my $index = -f catfile($a, 'index.json') ? _readJson(catfile($a, 'index.json')) : undef;
	$body->{files}{'cache/albumart.json'} = $index if $index;
	if (opendir(my $dh, $a)) {
		for my $n (grep { $_ ne 'index.json' && !/^\./ && -f catfile($a, $_) } readdir $dh) {
			if (open(my $fh, '<:raw', catfile($a, $n))) { local $/; $art{$n} = MIME::Base64::encode_base64(<$fh>, ''); close $fh }
		}
		closedir $dh;
	}
	$body->{folders} = { artwork => \%art };
	return $body;
}

sub _newId {
	my $kind = shift;
	my $base = 'mallard-backup-' . stamp(time());
	my $id = "$base-$kind";
	for (my $n = 1; -e catfile(dir(), "$id.json"); $n++) { $id = "$base-$n-$kind" }
	return $id;
}

# [body] kept as a new [kind] backup, the oldest dropped: its list entry.
sub keep {
	my ($kind, $body) = @_;
	my $d = dir();
	mkdir catdir(Slim::Utils::Prefs::dir(), 'plugin'); mkdir $d;
	my $id = _newId($kind);
	my $file = catfile($d, "$id.json");
	open(my $fh, '>:raw', "$file.tmp") or die "can't write a backup: $!\n";
	print $fh JSON::XS->new->utf8->encode($body);
	close $fh;
	rename "$file.tmp", $file or die "can't write a backup: $!\n";
	prune();
	my ($b) = grep { $_->{id} eq $id } @{ list() };
	return $b;
}

# A new [kind] backup: [done]->(its list entry), or [done]->(undef, error). MADE OFF LYRION'S THREAD by the helper program
# (BackupJob.pm, BackupHelper.pl: the covers read, turned to text and written there), one job at a time; where the program
# can't run, here as before. The documents are read from the store when its turn comes.
sub make {
	my ($kind, $done) = @_;
	my $id;
	Plugins::MallardHelper::BackupJob::run(sub {
		my $d = _dirs();
		$id = _newId($kind);
		my $docs = catfile($d, ".mallard-job-$id.docs");
		_writeJson($docs, head($kind));
		return { out => catfile($d, "$id.json"), inputs => [$docs], lines => { mode => 'make', docs => $docs, art => _art() } };
	}, sub {
		my ($ok, $why) = @_;
		unless (defined $ok) { my $b = eval { keep($kind, snapshot($kind)) }; return $b ? $done->($b) : $done->(undef, $@ || "can't write a backup") }
		return $done->(undef, "can't write a backup: $why") unless $ok;
		prune();
		my ($b) = grep { $_->{id} eq $id } @{ list() };
		$b ? $done->($b) : $done->(undef, "can't write a backup: it was let go at once");
	});
}

sub _dirs { mkdir catdir(Slim::Utils::Prefs::dir(), 'plugin'); my $d = dir(); mkdir $d; return $d }
sub _writeJson {
	my ($file, $v) = @_;
	open(my $fh, '>:raw', "$file.tmp") or die "can't write a backup: $!\n";
	print $fh JSON::XS->new->utf8->encode($v);
	close $fh or die "can't write a backup: $!\n";
	rename "$file.tmp", $file or die "can't write a backup: $!\n";
}

# A backup file brought back: one of ours, kept as "uploaded". Dies { status, message } when it isn't.
sub upload {
	my $body = shift;
	die { status => 400, message => "That isn't a backup file" } unless ref $body eq 'HASH';
	die { status => 400, message => "That isn't a backup of this server" } unless ($body->{app} // '') eq APP && ($body->{format} // 0) == 1 && ref $body->{files} eq 'HASH';
	return keep('uploaded', $body);
}

# Backup [id] put back: a "before" backup, then its covers and documents. [done]->(what was written), or
# [done]->(undef, { status, message }). The covers' work (the backup read and checked, the "before" backup, the covers
# written) is the helper program's, off Lyrion's thread, in its turn after any backup asked before; the documents are put
# into the store here. Where the program can't run, all of it here as before (_restoreHere).
sub restore {
	my ($id, $done) = @_;
	my $p = fileOf($id) or return $done->(undef, { status => 404, message => "That backup isn't kept any more" });
	return $done->(undef, _mirroredErr()) if Plugins::MallardHelper::Store::mirrored();
	my $result;
	Plugins::MallardHelper::BackupJob::run(sub {
		die "409 The Mallard server keeps your data while it runs: restore there\n" if Plugins::MallardHelper::Store::mirrored();
		my $d = _dirs();
		my $before = _newId('before');
		my $docs = catfile($d, ".mallard-job-$before.docs");
		_writeJson($docs, head('before'));
		$result = catfile($d, ".mallard-job-$id.result.json");
		unlink $result;
		return { out => $result, inputs => [$docs], lines => { mode => 'restore', from => fileOf($id) || $p, app => APP, art => _art(),
			before_docs => $docs, before_out => catfile($d, "$before.json") } };
	}, sub {
		my ($ok, $why) = @_;
		unless (defined $ok) { my $n = eval { _restoreHere($id) }; return defined $n ? $done->($n) : $done->(undef, $@) }
		prune();
		unless ($ok) {
			return $done->(undef, { status => 0 + $1, message => $2, ($1 == 409 ? (server => 1) : ()) }) if ($why // '') =~ /^([0-9]{3}) (.*)$/s;
			return $done->(undef, { status => 500, message => "Couldn't put that backup back: $why" });
		}
		my $r = _readJson($result);
		unlink $result;
		return $done->(undef, { status => 500, message => "Couldn't put that backup back: no answer" }) unless ref $r eq 'HASH';
		Plugins::MallardHelper::ArtStore::forget();   # the covers are back
		# a server that began mirroring while the covers were written keeps the documents itself: none put here
		return $done->(undef, _mirroredErr()) if Plugins::MallardHelper::Store::mirrored();
		my $written = (0 + ($r->{written} || 0)) + _putDocs($r);
		$log->info("mallard backup: restored $id ($written files)") if $log;
		$done->($written);
	});
}

sub _mirroredErr { { status => 409, message => 'The Mallard server keeps your data while it runs: restore there', server => 1 } }

# The documents of a backup [body] put into the store: how many.
sub _putDocs {
	my ($docs) = plan(shift);
	my $written = 0;
	for my $name (sort keys %$docs) {
		my (undef, $rev) = Plugins::MallardHelper::Store::doc($name);
		$written++ if defined Plugins::MallardHelper::Store::put($name, $docs->{$name}, $rev);
	}
	return $written;
}

# The restore on Lyrion's thread (where the helper program can't run). Dies { status, message }. What was written.
sub _restoreHere {
	my $id = shift;
	my $p = fileOf($id) or die { status => 404, message => "That backup isn't kept any more" };
	my $body = _readJson($p);
	die { status => 400, message => "That isn't a backup of this server" } unless ref $body eq 'HASH' && ($body->{app} // '') eq APP && ref $body->{files} eq 'HASH';
	die _mirroredErr() if Plugins::MallardHelper::Store::mirrored();
	keep('before', snapshot('before'));
	my (undef, $index, $files) = plan($body);
	my $written = _putDocs($body);
	my $a = _art();
	mkdir catdir(Slim::Utils::Prefs::dir(), 'plugin'); mkdir $a;
	for my $n (sort keys %$files) {
		open(my $fh, '>:raw', catfile($a, $n)) or next;
		print $fh MIME::Base64::decode_base64(Plugins::MallardHelper::JS::str($files->{$n})); close $fh; $written++;
	}
	if (ref $index eq 'HASH' && open(my $fh, '>:raw', catfile($a, 'index.json.restore'))) {
		print $fh JSON::XS->new->utf8->encode($index); close $fh;
		rename catfile($a, 'index.json.restore'), catfile($a, 'index.json') and $written++;
	}
	Plugins::MallardHelper::ArtStore::forget();
	$log->info("mallard backup: restored $id ($written files)") if $log;
	return $written;
}

sub remove { my $p = fileOf(shift) or return 0; unlink($p) ? 1 : 0 }

# --- the schedule: every ten minutes, while no server mirrors the store ---
sub init { $log = shift; Plugins::MallardHelper::BackupJob::init($log); Slim::Utils::Timers::setTimer(undef, Time::HiRes::time() + 600, \&_tick) }
sub _tick {
	return if Plugins::MallardHelper::Nested::later(\&_tick);
	Slim::Utils::Timers::setTimer(undef, Time::HiRes::time() + 600, \&_tick);
	return if Plugins::MallardHelper::Store::mirrored();
	my ($settings) = Plugins::MallardHelper::Store::doc('settings');
	my ($st, $rev) = Plugins::MallardHelper::Store::doc('backup-state');
	my $now = time();
	return unless due(ref $settings eq 'HASH' ? $settings->{backupSchedule} : undef, $now, ref $st eq 'HASH' ? $st->{last} : undef);
	Plugins::MallardHelper::Store::put('backup-state', { last => dayOf($now) }, $rev);
	make('scheduled', sub { my ($b, $e) = @_; $log->info('mallard backup: ' . ($b ? "scheduled $b->{id}" : "the scheduled one failed: $e")) if $log });
}

# For the parity test.
sub _due { my ($schedule, $ms, $last) = @_; due($schedule, int($ms / 1000), $last) }
sub _list { my $d = shift; opendir(my $dh, $d) or return []; my @n = grep { /\.json\z/ } readdir $dh; closedir $dh; order(\@n, { map { ($_ => (-s catfile($d, $_)) || 0) } @n }) }
sub _plan { my ($docs, $index, $files) = plan(shift); { docs => $docs, index => $index, files => $files } }

1;
