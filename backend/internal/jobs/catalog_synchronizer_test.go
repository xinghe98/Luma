// 作品库同步器测试验证成功扫描会在同步后立即建立并唤醒资料任务。
package jobs

import (
	"context"
	"errors"
	"io"
	"log/slog"
	"testing"
	"time"

	"github.com/xinghe98/Luma/backend/internal/domain"
)

type recordingCatalogSync struct {
	calls  int
	onSync func()
}

func (s *recordingCatalogSync) Sync(context.Context) error {
	s.calls++
	if s.onSync != nil {
		s.onSync()
	}
	return nil
}

type recordingMetadataQueue struct {
	pending  []domain.ScanJob
	fail     bool
	scanID   string
	sourceID string
	calls    int
}

func (q *recordingMetadataQueue) PendingMetadataScans(context.Context) ([]domain.ScanJob, error) {
	return append([]domain.ScanJob(nil), q.pending...), nil
}

func (q *recordingMetadataQueue) QueueMetadataForScan(_ context.Context, scanID, sourceID string, _ time.Time) (int, error) {
	q.calls++
	q.scanID, q.sourceID = scanID, sourceID
	if q.fail {
		return 0, errors.New("入队失败")
	}
	q.pending = q.pending[1:]
	return 1, nil
}

func TestCatalogSynchronizerQueuesMetadataAfterSuccessfulSync(t *testing.T) {
	signal := NewSignal()
	metadataSignal := NewSignal()
	service := &recordingCatalogSync{}
	queue := &recordingMetadataQueue{}
	synchronizer, err := NewCatalogSynchronizer(service, signal, queue, metadataSignal,
		slog.New(slog.NewTextHandler(io.Discard, nil)))
	if err != nil {
		t.Fatal(err)
	}
	queue.pending = []domain.ScanJob{{ID: "scan_1", SourceID: "source_1"}}
	service.onSync = func() {
		queue.pending = append(queue.pending, domain.ScanJob{ID: "scan_2", SourceID: "source_2"})
		service.onSync = nil
	}
	synchronizer.syncAndQueue(context.Background())
	if service.calls != 1 || queue.calls != 1 || queue.scanID != "scan_1" || queue.sourceID != "source_1" {
		t.Fatalf("同步及入队结果错误：sync=%d queue=%#v", service.calls, queue)
	}
	select {
	case <-metadataSignal.C():
		queue.fail = true
		synchronizer.syncAndQueue(context.Background())
		queue.fail = false
		synchronizer.syncAndQueue(context.Background())
		if len(queue.pending) != 0 || queue.calls != 3 || queue.scanID != "scan_2" {
			t.Fatal("后续扫描未重试成功")
		}
	default:
		t.Fatal("资料 Worker 未被唤醒")
	}
}
