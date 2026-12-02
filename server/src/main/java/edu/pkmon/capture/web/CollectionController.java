package edu.pkmon.capture.web;

import edu.pkmon.capture.dto.CaptureDtos.ApiEnvelope;
import edu.pkmon.capture.dto.CaptureDtos.BagResponse;
import edu.pkmon.capture.dto.CaptureDtos.DexResponse;
import edu.pkmon.capture.dto.CaptureDtos.CollectionSummaryResponse;
import edu.pkmon.capture.port.CurrentUserProvider;
import edu.pkmon.capture.service.CollectionService;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 收藏查询（口径统一，胡豪 11/30）：summary / dex / bag 三个视图共用
 * CollectionService 内同一份账号收藏记录，数字互相对得上。
 * 只读统计，不写入、不发奖。
 */
@RestController
@RequestMapping({"/api/v1/collection", "/collection"})
public class CollectionController {

    private final CollectionService collectionService;
    private final CurrentUserProvider currentUser;

    public CollectionController(CollectionService collectionService,
                               CurrentUserProvider currentUser) {
        this.collectionService = collectionService;
        this.currentUser = currentUser;
    }

    @GetMapping("/summary")
    public ApiEnvelope summary() {
        String userId = currentUser.currentUserId();
        CollectionSummaryResponse response = collectionService.summary(userId);
        return ApiEnvelope.ok(response);
    }

    @GetMapping("/dex")
    public ApiEnvelope dex() {
        String userId = currentUser.currentUserId();
        DexResponse response = collectionService.dex(userId);
        return ApiEnvelope.ok(response);
    }

    @GetMapping("/bag")
    public ApiEnvelope bag() {
        String userId = currentUser.currentUserId();
        BagResponse response = collectionService.bag(userId);
        return ApiEnvelope.ok(response);
    }

    /**
     * 统计接口：按周、区域、物种返回收录数统计。
     * 硬要求：三种口径合计等于 summary 的累计数。
     */
    @GetMapping("/stats")
    public ApiEnvelope stats(@org.springframework.web.bind.annotation.RequestParam(value = "by", defaultValue = "week") String by) {
        String userId = currentUser.currentUserId();
        return ApiEnvelope.ok(collectionService.stats(userId, by));
    }
}
