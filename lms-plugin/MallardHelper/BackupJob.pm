package Plugins::MallardHelper::BackupJob;

# THE BACKUPS' HELPER PROGRAM, STARTED AND WATCHED (bug-list item 276f; BackupHelper.pl). Backup.pm hands each make and
# restore here: ONE JOB AT A TIME, IN THE ORDER ASKED (a scheduled backup asked during a restore is made after it, from
# what the restore put back), so two jobs never write the covers' folder or choose a backup's name at once.
#   run($prepare, $done)   queued; when its turn comes [prepare]->() answers the job ({ lines => {key => value}, out =>
#                          the file it makes, inputs => [files to remove after] }) — made THEN, so what it reads is what
#                          is there when it runs — and the program is started with Lyrion's own perl ($^X, Proc::Background)
#                          and looked at every quarter second, a timer at a time. [done]->(1) when it made [out],
#                          [done]->(0, $why) when it failed ($why "<status> <words>" when it said so), [done]->(undef)
#                          where the program can't run here (no perl to start, Proc::Background missing): the caller then
#                          does the work on Lyrion's thread, still in its turn. A prepare that dies is [done]->(0, $error).

use strict;
use File::Spec;
use File::Spec::Functions qw(catfile);
use File::Basename ();
use Time::HiRes;
# Slim::Utils::Timers is Lyrion's, loaded before any plugin (no `use`: the parity harness loads Backup.pm without Lyrion)
use Plugins::MallardHelper::Nested;

use constant LIMIT => 900;   # seconds the program may take
use constant LOOK  => 0.25;

my $SCRIPT = catfile(File::Basename::dirname(File::Spec->rel2abs(__FILE__)), 'BackupHelper.pl');
my ($log, $proc, @queue);

sub init { $log = shift }

sub busy { ($proc || @queue) ? 1 : 0 }

# Whether the program can run here (Lyrion's own perl, never a packed executable).
sub canRun { !$ENV{MALLARD_BACKUP_INTHREAD} && $^X && $^X =~ /perl[^\/\\]*$/i && -f $SCRIPT ? 1 : 0 }

sub run {
	my ($prepare, $done) = @_;
	push @queue, [ $prepare, $done ];
	_next();
}

sub _answer { my ($done, @r) = @_; eval { $done->(@r); 1 } or ($log && $log->warn("mallard backup: $@")) }

sub _next {
	while (!$proc && (my $q = shift @queue)) {
		my ($prepare, $done) = @$q;
		unless (canRun()) { _answer($done, undef); next }
		my $job = eval { $prepare->() };
		unless (ref $job eq 'HASH' && $job->{out}) { (my $e = $@ || 'nothing to do') =~ s/\s+$//; _answer($done, 0, $e); next }
		_start($job, $done) or next;
		return;
	}
}

sub _start {
	my ($job, $done) = @_;
	my $out = $job->{out};
	my $file = "$out.job";
	unlink "$out.err", "$out.tmp";
	my @lines = map { "inc\t$_" } grep { defined $_ && !ref $_ && !/[\t\r\n]/ } @INC;
	for my $k (sort keys %{ $job->{lines} }) {
		my $v = $job->{lines}{$k};
		next unless defined $v;
		$v = '' . $v;
		utf8::encode($v) if utf8::is_utf8($v);
		next if $v =~ /[\t\r\n]/;
		push @lines, "$k\t$v";
	}
	push @lines, "out\t$out";
	my $clean = sub { unlink $file, "$out.err", "$out.tmp", @{ $job->{inputs} || [] } };
	my $fh;
	my $wrote = open($fh, '>', $file) && binmode($fh) && (print $fh map { "$_\n" } @lines) && close($fh);
	unless ($wrote) { $clean->(); _answer($done, 0, "can't write the job: $!"); return 0 }
	my @args = ($^X, $SCRIPT, $file);
	my $p = eval {
		require Proc::Background;
		$^O eq 'MSWin32' ? Proc::Background->new(join ' ', map { qq{"$_"} } @args) : Proc::Background->new(@args);
	};
	unless ($p) { $clean->(); _answer($done, undef); return 0 }   # not here: on Lyrion's thread
	$proc = $p;
	my $started = Time::HiRes::time();
	my $look; $look = sub {
		return unless $proc && $proc == $p;
		return if Plugins::MallardHelper::Nested::later($look);
		if ($p->alive) {
			return Slim::Utils::Timers::setTimer(undef, Time::HiRes::time() + LOOK, $look) if Time::HiRes::time() - $started <= LIMIT;
			eval { $p->die };
		}
		undef $proc; undef $look;
		my $why = '';
		if (open(my $ef, '<', "$out.err")) { local $/; $why = <$ef> // ''; close $ef; $why =~ s/\s+$//; }
		my $made = !length $why && -f $out;
		$why = 'the backup helper program took longer than ' . LIMIT . ' s' if !$made && !length $why && Time::HiRes::time() - $started > LIMIT;
		$clean->();
		$log->info(sprintf('mallard backup: the helper program %s in %.1f s', $made ? 'ended' : "failed: " . ($why || 'no answer'), Time::HiRes::time() - $started)) if $log;
		if ($made) { _answer($done, 1) } else { _answer($done, 0, $why || 'the backup helper program gave no answer') }
		_next();
	};
	Slim::Utils::Timers::setTimer(undef, Time::HiRes::time() + LOOK, $look);
	return 1;
}

1;
