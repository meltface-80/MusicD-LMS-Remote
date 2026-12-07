#!/usr/bin/perl
# THE BACKUPS' HELPER PROGRAM (bug-list item 276f). Lyrion runs on one thread; a backup reads every saved cover, turns it
# into text (base64) and writes one JSON file of them all, and a restore reads that file back and writes every cover:
# on a library with thousands of covers, seconds of Lyrion's thread. This program does that work instead, started by
# BackupJob.pm with Lyrion's own perl ($^X), as the index's helper is. Lyrion's thread only reads and writes the store's
# documents (they live in Lyrion's own process).
#   perl BackupHelper.pl <job file>
# The job file is lines of "<key>\t<value>": inc (each of Lyrion's @INC, so its bundled JSON::XS loads), mode, out, and
#   mode make:    docs (the backup's head and documents, written by Backup.pm), art (the covers' folder) → <out>, the
#                 backup: the documents, the covers' index as files."cache/albumart.json", each cover in folders.artwork;
#   mode restore: from (the backup to put back), app (whose backup it must be), art, before_docs, before_out → first
#                 the backup is read and checked (nothing is written when it isn't one of ours), then a "before" backup
#                 of the covers as they are (before_out), then the backup's covers and their index, then <out>: the
#                 backup's documents ({ files, written }) for Backup.pm to put into the store.
# Every file is written to a temporary name and renamed. <out>.err when it fails ("<status> <words>" when the caller's
# answer is known); exit 0 on success.

use strict;

my (%job, @inc);
BEGIN {
	my $file = $ARGV[0];
	if (defined $file && open(my $fh, '<', $file)) {
		binmode $fh;
		while (my $l = <$fh>) {
			$l =~ s/[\r\n]+$//;
			my ($k, $v) = split /\t/, $l, 2;
			next unless defined $v;
			if ($k eq 'inc') { push @inc, $v } else { $job{$k} = $v }
		}
		close $fh;
	}
	unshift @INC, @inc;
}

my $out = $job{out};
exit 2 unless $out;
my $ok = eval { run(); 1 };
unless ($ok) {
	my $err = $@ || 'unknown';
	unlink "$out.tmp";
	if (open(my $fh, '>', "$out.err")) { print $fh $err; close $fh }
	exit 1;
}
exit 0;

sub run {
	require JSON::XS;
	require MIME::Base64;
	eval { setpriority(0, 0, getpriority(0, 0) + 10) } unless $^O eq 'MSWin32';   # behind Lyrion, as its scanner can be
	my $mode = $job{mode} // '';
	return _write($out, snapshot($job{docs}, $job{art})) if $mode eq 'make';
	return restore() if $mode eq 'restore';
	die "no such job: $mode\n";
}

sub _slurp { my $p = shift; open(my $fh, '<:raw', $p) or return undef; local $/; my $b = <$fh>; close $fh; $b }
sub _json { my $b = _slurp(shift); defined $b ? eval { JSON::XS->new->utf8->decode($b) } : undef }

sub _write {
	my ($file, $body) = @_;
	open(my $fh, '>:raw', "$file.tmp") or die "can't write a backup: $!\n";
	print $fh JSON::XS->new->utf8->encode($body);
	close $fh or die "can't write a backup: $!\n";
	rename "$file.tmp", $file or die "can't write a backup: $!\n";
}

# A cover's name as kept in a backup: a name, never a path, never the index (Backup.pm plan's rule).
sub artName { my $n = shift; defined $n && length $n && $n ne 'index.json' && $n !~ /[\/\\]/ && $n !~ /^\./ }

# The backup: its head and documents (from [docs]) with the covers of folder [art] laid in (Backup.pm snapshot's shape).
sub snapshot {
	my ($docs, $art) = @_;
	my $body = _json($docs);
	die "the backup's documents couldn't be read\n" unless ref $body eq 'HASH' && ref $body->{files} eq 'HASH';
	my %covers;
	if (defined $art && length $art) {
		my $index = -f "$art/index.json" ? _json("$art/index.json") : undef;
		$body->{files}{'cache/albumart.json'} = $index if $index;
		if (opendir(my $dh, $art)) {
			for my $n (grep { artName($_) && -f "$art/$_" } readdir $dh) {
				my $b = _slurp("$art/$n");
				$covers{$n} = MIME::Base64::encode_base64($b, '') if defined $b;
			}
			closedir $dh;
		}
	}
	$body->{folders} = { artwork => \%covers };
	return $body;
}

sub restore {
	my $art = $job{art};
	die "404 That backup isn't kept any more\n" unless defined $job{from} && -f $job{from};
	my $body = _json($job{from});
	die "400 That isn't a backup of this server\n"
		unless ref $body eq 'HASH' && ($body->{app} // '') eq ($job{app} // '') && ref $body->{files} eq 'HASH';
	# the covers as they are, kept first (the documents in it are the store's, written by Backup.pm)
	_write($job{before_out}, snapshot($job{before_docs}, $art)) if $job{before_out};
	mkdir $art;
	my $written = 0;
	my $covers = ref $body->{folders} eq 'HASH' && ref $body->{folders}{artwork} eq 'HASH' ? $body->{folders}{artwork} : {};
	for my $n (sort grep { artName($_) } keys %$covers) {
		next if ref $covers->{$n};
		open(my $fh, '>:raw', "$art/$n") or next;
		print $fh MIME::Base64::decode_base64(defined $covers->{$n} ? '' . $covers->{$n} : '');
		close $fh and $written++;
	}
	my $index = $body->{files}{'cache/albumart.json'};
	if (ref $index eq 'HASH' && open(my $fh, '>:raw', "$art/index.json.restore")) {
		print $fh JSON::XS->new->utf8->encode($index); close $fh;
		rename "$art/index.json.restore", "$art/index.json" and $written++;
	}
	my %files = %{ $body->{files} };
	delete $files{'cache/albumart.json'};
	_write($out, { files => \%files, written => 0 + $written });
}
