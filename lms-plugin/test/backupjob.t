#!/usr/bin/perl
# Backups off Lyrion's thread (item 276f; BackupHelper.pl, BackupJob.pm, Backup.pm): the helper program, run for real,
#   - makes a backup in the server's format: the store's documents, the covers' index, every cover as base64;
#   - puts one back: checked first (nothing written when it isn't ours), a "before" backup of the covers as they were,
#     the covers (a name, never a path) and their index; the documents into the store on Lyrion's side, the server's
#     secrets left out;
#   - one job at a time, in the order asked (a backup asked during a restore is made from what it put back);
#   - where the program can't run, the same answers made on Lyrion's thread.
use strict;
use warnings;
use FindBin;
use File::Temp qw(tempdir);
use File::Path qw(mkpath);
use JSON::XS ();
use MIME::Base64 ();
use POSIX ();
use Time::HiRes ();

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }

my $tmp = tempdir(CLEANUP => 1);
# the plugin from a real path (BackupJob finds its program beside itself)
mkpath("$tmp/lib/Plugins");
symlink("$FindBin::Bin/../MallardHelper", "$tmp/lib/Plugins/MallardHelper") or die "symlink: $!";
unshift @INC, "$tmp/lib";
my $art = "$tmp/prefs/plugin/mallard-artwork";
mkpath($art);
my (@timers, %docs, @put, $mirrored, $forgot);
{ no warnings 'once';
	$INC{$_} = 1 for qw(Slim/Utils/Timers.pm);
	*Slim::Utils::Timers::setTimer = sub { push @timers, $_[2] };
	*Slim::Utils::Prefs::dir = sub { "$tmp/prefs" };
	*Plugins::MallardHelper::Store::doc = sub { my $d = $docs{ $_[0] }; $d ? ($d->[0], $d->[1]) : (undef, 0) };
	*Plugins::MallardHelper::Store::put = sub { my ($n, $v, $rev) = @_; push @put, $n; $docs{$n} = [ $v, ($rev || 0) + 1 ]; $rev + 1 };
	*Plugins::MallardHelper::Store::mirrored = sub { $mirrored };
	*Plugins::MallardHelper::ArtStore::dir = sub { $art };
	*Plugins::MallardHelper::ArtStore::forget = sub { $forgot++ };
	*Plugins::MallardHelper::Plugin::VERSION = sub { '9.9.9' };
}
# Proc::Background (Lyrion bundles it; plain Perl hasn't): a fork and exec, as it does on Unix; how many run at once
my ($alive, $most) = (0, 0);
{ package Proc::Background;
	$INC{'Proc/Background.pm'} = 1;
	our $started = 0;
	sub new { my ($c, @a) = @_; $started++; $alive++; $most = $alive if $alive > $most; my $pid = fork(); die "fork: $!" unless defined $pid; if (!$pid) { exec(@a) or POSIX::_exit(99) } bless { pid => $pid }, $c }
	sub alive { my $s = shift; return 0 if $s->{done}; my $r = waitpid($s->{pid}, POSIX::WNOHANG()); return 1 if $r == 0; $s->{done} = 1; $alive--; 0 }
	sub die { kill 9, $_[0]{pid} }
}
require Plugins::MallardHelper::Backup;
my $B = 'Plugins::MallardHelper::Backup';
my $bdir = "$tmp/prefs/plugin/mallard-backups";

# the timers run as Lyrion would, until [until] says so (or 30 s)
sub drive { my $until = shift; my $end = time() + 30; until ($until->() || time() > $end) { my $t = shift @timers or last; Time::HiRes::sleep(0.02); $t->() } }
sub readJson { open(my $fh, '<:raw', shift) or return undef; local $/; my $b = <$fh>; close $fh; eval { JSON::XS->new->utf8->decode($b) } }
sub writeFile { my ($p, $b) = @_; open(my $fh, '>:raw', $p) or die; print $fh $b; close $fh }

# ---- the store and the covers as they are -------------------------------------------------------------------------
%docs = (favourites => [ { entries => [ { key => 'kid a|radiohead' } ] }, 4 ], settings => [ { shelf => 1 }, 2 ]);
writeFile("$art/art-aa.jpg", "\xff\xd8 cover one");
writeFile("$art/art-bb.png", "\x89PNG cover two");
writeFile("$art/index.json", '{"kid a|radiohead":"art-aa.jpg"}');

# ---- a backup made by the helper program --------------------------------------------------------------------------
my @got;
$B->can('make')->('manual', sub { push @got, [@_] });
ok('asked: the program started, nothing answered yet (Lyrion goes on)', $Proc::Background::started == 1 && !@got);
drive(sub { @got });
my $made = $got[0][0];
my $body = $made && readJson("$bdir/$made->{id}.json");
ok('made: its list entry (' . ($made ? $made->{id} : 'none') . ')', $made && $made->{kind} eq 'manual' && $made->{bytes} > 0);
ok('in the server\'s format: the documents, the covers\' index, every cover', $body && $body->{app} eq 'musicd-lms-remote' && $body->{format} == 1
	&& $body->{version} eq '9.9.9' && $body->{files}{'favourites.json'}{entries}[0]{key} eq 'kid a|radiohead'
	&& $body->{files}{'cache/albumart.json'}{'kid a|radiohead'} eq 'art-aa.jpg'
	&& MIME::Base64::decode_base64($body->{folders}{artwork}{'art-bb.png'}) eq "\x89PNG cover two"
	&& !exists $body->{folders}{artwork}{'index.json'});
ok('nothing of the job left behind', !(grep { /^\.mallard-job/ } do { opendir(my $d, $bdir); readdir $d }));

# ---- a backup to put back: another cover, a name that is a path, another favourite, a secret -----------------------
my $back = { app => 'musicd-lms-remote', format => 1, kind => 'uploaded', files => {
		'favourites.json' => { entries => [ { key => 'ok computer|radiohead' } ] }, 'lms-settings.json' => { shelf => 0, password => 'secret' },
		'cache/albumart.json' => { 'ok computer|radiohead' => 'art-cc.jpg' } },
	folders => { artwork => { 'art-cc.jpg' => MIME::Base64::encode_base64('cover three', ''), '../escaped' => MIME::Base64::encode_base64('no', ''),
		'.hidden' => MIME::Base64::encode_base64('no', ''), 'index.json' => MIME::Base64::encode_base64('no', '') } } };
my $upId = 'mallard-backup-20260101-000000-uploaded';
writeFile("$bdir/$upId.json", JSON::XS->new->utf8->encode($back));

# three asked at once: a backup, the restore, another backup — one program at a time, in that order
@got = (); @put = (); $forgot = 0; $Proc::Background::started = 0;
my @order;
$B->can('make')->('manual', sub { push @order, 'first'; push @got, [ 'first', @_ ] });
$B->can('restore')->($upId, sub { push @order, 'restore'; push @got, [ 'restore', @_ ] });
$B->can('make')->('manual', sub { push @order, 'after'; push @got, [ 'after', @_ ] });
ok('one program at a time', $Proc::Background::started == 1);
drive(sub { @got == 3 });
ok('…all three, in the order asked (' . join(', ', @order) . '), never two at once', join(',', @order) eq 'first,restore,after' && $most == 1);
my ($r) = grep { $_->[0] eq 'restore' } @got;
ok('put back: ' . ($r->[1] // 'nothing') . ' written (a cover, its index, two documents)', defined $r->[1] && $r->[1] == 4);
ok('the covers: the backup\'s, by name only (never a path, a dot file or the index)', -f "$art/art-cc.jpg" && !-e "$tmp/prefs/plugin/escaped"
	&& !-e "$art/.hidden" && do { open(my $f, '<', "$art/art-cc.jpg"); local $/; <$f> } eq 'cover three'
	&& readJson("$art/index.json")->{'ok computer|radiohead'} eq 'art-cc.jpg');
ok('the documents into the store, the server\'s secrets left out', join(',', sort @put) eq 'favourites,settings'
	&& $docs{favourites}[0]{entries}[0]{key} eq 'ok computer|radiohead' && !exists $docs{settings}[0]{password} && $forgot >= 1);
my @list = @{ $B->can('list')->() };
my ($before) = grep { $_->{kind} eq 'before' } @list;
my $bb = $before && readJson("$bdir/$before->{id}.json");
ok('a "before" backup first: the covers and documents as they were', $bb && $bb->{folders}{artwork}{'art-aa.jpg'} && !$bb->{folders}{artwork}{'art-cc.jpg'}
	&& $bb->{files}{'favourites.json'}{entries}[0]{key} eq 'kid a|radiohead');
my ($after) = grep { $_->[0] eq 'after' } @got;
my $ab = $after->[1] && readJson("$bdir/$after->[1]{id}.json");
ok('the backup asked after the restore is made from what it put back', $ab && $ab->{folders}{artwork}{'art-cc.jpg'}
	&& $ab->{files}{'favourites.json'}{entries}[0]{key} eq 'ok computer|radiohead');

# ---- refused: not ours (nothing written, no "before"), gone, while a server keeps the data -------------------------
my $badId = 'mallard-backup-20260102-000000-uploaded';
writeFile("$bdir/$badId.json", '{"app":"something else","files":{}}');
my $beforeCount = grep { $_->{kind} eq 'before' } @{ $B->can('list')->() };
@got = (); $B->can('restore')->($badId, sub { push @got, [@_] }); drive(sub { @got });
ok('not one of ours: 400, and no "before" backup made (' . ($got[0][1]{message} // '') . ')', !defined $got[0][0] && $got[0][1]{status} == 400
	&& (grep { $_->{kind} eq 'before' } @{ $B->can('list')->() }) == $beforeCount);
@got = (); $B->can('restore')->('mallard-backup-20300101-000000-manual', sub { push @got, [@_] });
ok('one that isn\'t kept: 404 at once', @got && $got[0][1]{status} == 404);
@got = (); $B->can('make')->('manual', sub {}); $B->can('restore')->($upId, sub { push @got, [@_] });
unlink "$bdir/$upId.json";   # let go while the backup before it was made
drive(sub { @got });
ok('one let go while it waited its turn: 404 from the program', @got && $got[0][1]{status} == 404);
$mirrored = 1; @got = (); $B->can('restore')->($badId, sub { push @got, [@_] });
ok('while a server keeps the data: 409, server', @got && $got[0][1]{status} == 409 && $got[0][1]{server});
$mirrored = 0;

# ---- where the program can't run: the same, on Lyrion's thread -----------------------------------------------------
{
	local $ENV{MALLARD_BACKUP_INTHREAD} = 1;
	$Proc::Background::started = 0; @got = ();
	$B->can('make')->('manual', sub { push @got, [@_] });
	my $hb = $got[0] && $got[0][0] && readJson("$bdir/$got[0][0]{id}.json");
	ok('no program: made here, at once, the same backup', $Proc::Background::started == 0 && $hb && $hb->{folders}{artwork}{'art-cc.jpg'}
		&& $hb->{files}{'cache/albumart.json'});
	writeFile("$bdir/$upId.json", JSON::XS->new->utf8->encode($back));
	@got = (); $B->can('restore')->($upId, sub { push @got, [@_] });
	ok('…and put back here, the same count', $got[0] && defined $got[0][0] && $got[0][0] == 4);
}

# ---- the program on its own: no job, a job of another kind --------------------------------------------------------
my $script = "$FindBin::Bin/../MallardHelper/BackupHelper.pl";
ok('no job: it does nothing', (system($^X, $script, "$tmp/nojob") >> 8) == 2);
writeFile("$tmp/odd.job", "mode\tnope\nout\t$tmp/odd.out\n");
ok('a job it doesn\'t know: failed, saying so', (system($^X, $script, "$tmp/odd.job") >> 8) == 1 && -f "$tmp/odd.out.err" && !-f "$tmp/odd.out");

print "\n$pass/" . ($pass + $fail) . " backup job tests passed.\n";
exit($fail ? 1 : 0);
