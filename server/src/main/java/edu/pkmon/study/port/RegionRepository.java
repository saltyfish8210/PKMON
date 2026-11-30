package edu.pkmon.study.port;

import edu.pkmon.study.domain.Region;
import java.util.List;
import java.util.Optional;

/**
 * 区域配置读取端口（M07 董欣毓，动态读取真实校园区域与围栏半径配置）。
 */
public interface RegionRepository {

    /**
     * 按区域编号查询配置。
     *
     * @param regionId 区域编号
     * @return 区域配置
     */
    Optional<Region> findRegion(String regionId);

    /**
     * 查询所有可用区域。
     *
     * @return 区域列表
     */
    List<Region> findAllRegions();
}
