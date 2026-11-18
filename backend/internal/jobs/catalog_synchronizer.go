package jobs

import (
	"context"
	"errors"
	"log/slog"
	"time"

	"github.com/xinghe98/Luma/backend/internal/domain"
)

type CatalogSynchronizerUseCase interface {
	Sync(context.Context) error
}

// CatalogMetadataQueue 在同步完成后创建一次扫描对应的资料任务。
type CatalogMetadataQueue interface {
	PendingMetadataScans(context.Context) ([]domain.ScanJob, error)
	QueueMetadataForScan(context.Context, string, string, time.Time) (int, error)
}

type CatalogSynchronizer struct {
	service        CatalogSynchronizerUseCase
	signal         *Signal
	queue          CatalogMetadataQueue
	metadataSignal *Signal
	logger         *slog.Logger
}

// NewCatalogSynchronizer 创建扫描后同步作品库并安排资料任务的后台服务。
func NewCatalogSynchronizer(service CatalogSynchronizerUseCase, signal *Signal, queue CatalogMetadataQueue, metadataSignal *Signal, logger *slog.Logger) (*CatalogSynchronizer, error) {
	if service == nil || signal == nil || queue == nil || metadataSignal == nil || logger == nil {
		return nil, errors.New("作品库后台整理依赖不能为空")
	}
	return &CatalogSynchronizer{service: service, signal: signal, queue: queue, metadataSignal: metadataSignal, logger: logger}, nil
}

// Run 启动时补办已提交的扫描，随后由信号或定时器触发下一轮，直到上下文取消。
func (s *CatalogSynchronizer) Run(ctx context.Context) error {
	s.syncAndQueue(ctx)
	ticker := time.NewTicker(15 * time.Minute)
	defer ticker.Stop()
	for {
		select {
		case <-ctx.Done():
			return nil
		case <-s.signal.C():
			s.syncAndQueue(ctx)
		case <-ticker.C:
			s.syncAndQueue(ctx)
		}
	}
}

// syncAndQueue 仅处理本轮整理前已提交的扫描，入队失败时由下一轮重新读取。
func (s *CatalogSynchronizer) syncAndQueue(ctx context.Context) {
	scans, err := s.queue.PendingMetadataScans(ctx)
	if err != nil {
		if ctx.Err() == nil {
			s.logger.Error("读取待整理扫描失败", "error", err)
		}
		return
	}
	if err := s.sync(ctx); err != nil {
		if !errors.Is(err, context.Canceled) {
			s.logger.Error("作品库整理失败", "error", err)
		}
		return
	}
	for _, event := range scans {
		if ctx.Err() != nil {
			return
		}
		if _, err := s.queue.QueueMetadataForScan(ctx, event.ID, event.SourceID, time.Now().UTC()); err != nil {
			s.logger.Error("创建扫描资料任务失败", "scan_id", event.ID, "source_id", event.SourceID, "error", err)
			continue
		}
		s.metadataSignal.Notify()
	}
}

func (s *CatalogSynchronizer) sync(ctx context.Context) error {
	syncCtx, cancel := context.WithTimeout(ctx, 2*time.Minute)
	defer cancel()
	return s.service.Sync(syncCtx)
}
