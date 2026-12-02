import fs from 'node:fs';
import { fileURLToPath } from 'node:url';

const DEFAULT_REGIONS_FILE_PATH = fileURLToPath(
  new URL('../resources/regions.json', import.meta.url),
);

const PROVINCE_ALIASES = new Map([
  ['서울', '서울특별시'],
  ['서울시', '서울특별시'],
  ['부산', '부산광역시'],
  ['부산시', '부산광역시'],
  ['대구', '대구광역시'],
  ['대구시', '대구광역시'],
  ['인천', '인천광역시'],
  ['인천시', '인천광역시'],
  ['대전', '대전광역시'],
  ['대전시', '대전광역시'],
  ['울산', '울산광역시'],
  ['울산시', '울산광역시'],
  ['세종', '세종특별자치시'],
  ['세종시', '세종특별자치시'],
  ['경기', '경기도'],
  ['강원', '강원특별자치도'],
  ['강원도', '강원특별자치도'],
  ['충북', '충청북도'],
  ['충남', '충청남도'],
  ['전북', '전북특별자치도'],
  ['전라북도', '전북특별자치도'],
  ['전남', '전남광주통합특별시'],
  ['전라남도', '전남광주통합특별시'],
  ['광주', '전남광주통합특별시'],
  ['광주시', '전남광주통합특별시'],
  ['광주광역시', '전남광주통합특별시'],
  ['경북', '경상북도'],
  ['경남', '경상남도'],
  ['제주', '제주특별자치도'],
  ['제주도', '제주특별자치도'],
]);

const NATIONWIDE_TOKENS = new Set(['전국', '대한민국', '전체']);

function buildDistrictIndex(districts) {
  const exactMap = new Map();
  const cityPrefixMap = new Map();

  for (const district of districts) {
    const neighborhoodsByName = new Map();
    for (const neighborhood of district.neighborhoods ?? []) {
      neighborhoodsByName.set(neighborhood.name, neighborhood);
    }

    const indexedDistrict = {
      code: district.code,
      name: district.name,
      neighborhoodsByName,
    };
    exactMap.set(district.name, indexedDistrict);

    const spaceIndex = district.name.indexOf(' ');
    if (spaceIndex > 0) {
      const parentCityName = district.name.slice(0, spaceIndex);
      if (!cityPrefixMap.has(parentCityName)) {
        const cityCodePrefix = district.code.slice(0, 4);
        cityPrefixMap.set(parentCityName, {
          code: `${cityCodePrefix}000000`,
          name: parentCityName,
          subDistricts: [],
        });
      }
      cityPrefixMap.get(parentCityName).subDistricts.push(indexedDistrict);
    }
  }

  return { exactMap, cityPrefixMap };
}

export class RegionCatalogService {
  constructor({ catalogPath = DEFAULT_REGIONS_FILE_PATH, rawCatalog = null } = {}) {
    const loadedCatalog =
      rawCatalog ?? JSON.parse(fs.readFileSync(catalogPath, { encoding: 'utf8' }));

    this.provincesByName = new Map();
    this.regionsByCode = new Map();

    for (const province of loadedCatalog.provinces ?? []) {
      const { exactMap, cityPrefixMap } = buildDistrictIndex(province.districts ?? []);
      const indexedProvince = {
        code: province.code,
        name: province.name,
        districtsByName: exactMap,
        cityGroupsByName: cityPrefixMap,
      };
      this.provincesByName.set(province.name, indexedProvince);
      this.regionsByCode.set(province.code, {
        code: province.code,
        provinceName: province.name,
        districtName: null,
        neighborhoodName: null,
      });

      for (const district of exactMap.values()) {
        if (!this.regionsByCode.has(district.code)) {
          this.regionsByCode.set(district.code, {
            code: district.code,
            provinceName: province.name,
            districtName: district.name,
            neighborhoodName: null,
          });
        }
        for (const neighborhood of district.neighborhoodsByName.values()) {
          this.regionsByCode.set(neighborhood.code, {
            code: neighborhood.code,
            provinceName: province.name,
            districtName: district.name,
            neighborhoodName: neighborhood.name,
          });
        }
      }

      for (const cityGroup of cityPrefixMap.values()) {
        if (!this.regionsByCode.has(cityGroup.code)) {
          this.regionsByCode.set(cityGroup.code, {
            code: cityGroup.code,
            provinceName: province.name,
            districtName: cityGroup.name,
            neighborhoodName: null,
          });
        }
      }
    }
  }

  normalizeProvinceName(rawProvinceToken) {
    if (typeof rawProvinceToken !== 'string') {
      return null;
    }
    const trimmed = rawProvinceToken.trim();
    if (this.provincesByName.has(trimmed)) {
      return trimmed;
    }
    const mappedName = PROVINCE_ALIASES.get(trimmed);
    if (mappedName && this.provincesByName.has(mappedName)) {
      return mappedName;
    }
    return null;
  }

  parseRecipientRegions(rawRegionsText) {
    if (typeof rawRegionsText !== 'string') {
      return [];
    }

    const segments = rawRegionsText
      .split(',')
      .map((segment) => segment.trim().replace(/\s+/g, ' '))
      .filter((segment) => segment.length > 0);

    if (segments.length === 0) {
      return [];
    }

    if (segments.length === 1 && NATIONWIDE_TOKENS.has(segments[0])) {
      return [];
    }

    const resolvedRegions = [];
    const seenKeys = new Set();

    for (const segment of segments) {
      if (NATIONWIDE_TOKENS.has(segment)) {
        return [];
      }

      const parsedRegion = this.parseSingleRegionSegment(segment);
      if (!parsedRegion) {
        continue;
      }

      const dedupeKey = `${parsedRegion.code}|${parsedRegion.provinceName}|${parsedRegion.districtName ?? ''}|${parsedRegion.neighborhoodName ?? ''}`;
      if (!seenKeys.has(dedupeKey)) {
        seenKeys.add(dedupeKey);
        resolvedRegions.push(parsedRegion);
      }
    }

    return resolvedRegions;
  }

  parseSingleRegionSegment(segment) {
    const tokens = segment.trim().split(/\s+/).filter(Boolean);
    if (tokens.length === 0) {
      return null;
    }

    const provinceName = this.normalizeProvinceName(tokens[0]);
    if (!provinceName) {
      return null;
    }

    const province = this.provincesByName.get(provinceName);
    if (tokens.length === 1 || tokens[1] === '전체' || tokens[1] === '전역') {
      return {
        code: province.code,
        provinceName: province.name,
        districtName: null,
        neighborhoodName: null,
      };
    }

    // 세종특별자치시는 광역·기초 단층제이므로 "세종특별자치시 조치원읍" 형태를 지원합니다.
    if (province.name === '세종특별자치시') {
      const sejongDistrict = province.districtsByName.get('세종시');
      const candidateToken = tokens[1] === '세종시' ? tokens[2] : tokens[1];
      if (!candidateToken || candidateToken === '전체' || candidateToken === '전역') {
        return {
          code: province.code,
          provinceName: province.name,
          districtName: tokens[1] === '세종시' ? '세종시' : null,
          neighborhoodName: null,
        };
      }
      const matchedNeighborhood = sejongDistrict?.neighborhoodsByName.get(candidateToken);
      return {
        code: matchedNeighborhood?.code ?? sejongDistrict?.code ?? province.code,
        provinceName: province.name,
        districtName: '세종시',
        neighborhoodName: candidateToken,
      };
    }

    // "고양시 덕양구", "화성시 만세구", "포항시 북구" 등 2어절 시·군·구 우선 확인
    if (tokens.length >= 3) {
      const twoWordDistrictName = `${tokens[1]} ${tokens[2]}`;
      const compositeDistrict = province.districtsByName.get(twoWordDistrictName);
      if (compositeDistrict) {
        const neighborhoodToken =
          tokens.length >= 4 && tokens[3] !== '전체' && tokens[3] !== '전역' ? tokens[3] : null;
        if (!neighborhoodToken) {
          return {
            code: compositeDistrict.code,
            provinceName: province.name,
            districtName: compositeDistrict.name,
            neighborhoodName: null,
          };
        }
        const matchedNeighborhood = compositeDistrict.neighborhoodsByName.get(neighborhoodToken);
        return {
          code: matchedNeighborhood?.code ?? compositeDistrict.code,
          provinceName: province.name,
          districtName: compositeDistrict.name,
          neighborhoodName: neighborhoodToken,
        };
      }
    }

    const singleWordDistrictName = tokens[1];
    const exactDistrict = province.districtsByName.get(singleWordDistrictName);
    if (exactDistrict) {
      const neighborhoodToken =
        tokens.length >= 3 && tokens[2] !== '전체' && tokens[2] !== '전역' ? tokens[2] : null;
      if (!neighborhoodToken) {
        return {
          code: exactDistrict.code,
          provinceName: province.name,
          districtName: exactDistrict.name,
          neighborhoodName: null,
        };
      }
      const matchedNeighborhood = exactDistrict.neighborhoodsByName.get(neighborhoodToken);
      return {
        code: matchedNeighborhood?.code ?? exactDistrict.code,
        provinceName: province.name,
        districtName: exactDistrict.name,
        neighborhoodName: neighborhoodToken,
      };
    }

    // "경기도 수원시"처럼 일반구 산하 시 전체 단위로 발령된 경우
    const cityGroup = province.cityGroupsByName.get(singleWordDistrictName);
    if (cityGroup) {
      const neighborhoodToken =
        tokens.length >= 3 && tokens[2] !== '전체' && tokens[2] !== '전역' ? tokens[2] : null;
      if (neighborhoodToken) {
        for (const subDistrict of cityGroup.subDistricts) {
          const matchedNeighborhood = subDistrict.neighborhoodsByName.get(neighborhoodToken);
          if (matchedNeighborhood) {
            return {
              code: matchedNeighborhood.code,
              provinceName: province.name,
              districtName: subDistrict.name,
              neighborhoodName: neighborhoodToken,
            };
          }
        }
      }
      return {
        code: cityGroup.code,
        provinceName: province.name,
        districtName: cityGroup.name,
        neighborhoodName: neighborhoodToken,
      };
    }

    // 카탈로그에 아직 등록되지 않은 신규 행정구역명이어도 시·도 코드는 유지해 누락을 방지합니다.
    return {
      code: province.code,
      provinceName: province.name,
      districtName: singleWordDistrictName,
      neighborhoodName: tokens.length >= 3 ? tokens[2] : null,
    };
  }

  lookupRegionByCode(rawCode) {
    if (typeof rawCode !== 'string') {
      return null;
    }
    const trimmedCode = rawCode.trim();
    if (trimmedCode.length === 5 && /^[0-9]{5}$/.test(trimmedCode)) {
      return this.regionsByCode.get(`${trimmedCode}00000`) ?? null;
    }
    if (trimmedCode.length === 10 && /^[0-9]{10}$/.test(trimmedCode)) {
      return (
        this.regionsByCode.get(trimmedCode) ??
        this.regionsByCode.get(`${trimmedCode.slice(0, 5)}00000`) ??
        this.regionsByCode.get(`${trimmedCode.slice(0, 2)}00000000`) ??
        null
      );
    }
    return null;
  }

  regionsOverlap(targetRegion, filterRegion) {
    if (targetRegion.provinceName !== filterRegion.provinceName) {
      return false;
    }

    if (!targetRegion.districtName || !filterRegion.districtName) {
      return true;
    }

    if (targetRegion.districtName !== filterRegion.districtName) {
      const targetCoversFilterCity = filterRegion.districtName.startsWith(
        `${targetRegion.districtName} `,
      );
      const filterCoversTargetCity = targetRegion.districtName.startsWith(
        `${filterRegion.districtName} `,
      );
      return targetCoversFilterCity || filterCoversTargetCity;
    }

    if (!targetRegion.neighborhoodName || !filterRegion.neighborhoodName) {
      return true;
    }

    return targetRegion.neighborhoodName === filterRegion.neighborhoodName;
  }

  matchesRegionFilter(targetRegions, { regionQuery = null, regionCode = null } = {}) {
    if (!regionQuery && !regionCode) {
      return true;
    }

    // 전국 발령(targetRegions가 비어 있는 경우)은 모든 지역 조회에 매칭됩니다.
    if (!Array.isArray(targetRegions) || targetRegions.length === 0) {
      return true;
    }

    if (regionCode) {
      const resolvedFilterRegion = this.lookupRegionByCode(regionCode);
      if (resolvedFilterRegion) {
        const codeMatched = targetRegions.some((target) =>
          this.regionsOverlap(target, resolvedFilterRegion),
        );
        if (!codeMatched) {
          return false;
        }
      } else {
        const normalizedPrefix = regionCode.replace(/0+$/, '');
        const prefixMatched = targetRegions.some((target) =>
          target.code.startsWith(normalizedPrefix),
        );
        if (!prefixMatched) {
          return false;
        }
      }
    }

    if (regionQuery) {
      const trimmedQuery = regionQuery.trim();
      if (trimmedQuery.length === 0 || NATIONWIDE_TOKENS.has(trimmedQuery)) {
        return true;
      }

      const structuredFilter = this.parseSingleRegionSegment(trimmedQuery);
      if (structuredFilter) {
        return targetRegions.some((target) => this.regionsOverlap(target, structuredFilter));
      }

      const normalizedQuery = trimmedQuery.normalize('NFKC').toLowerCase();
      return targetRegions.some((target) => {
        const combinedLabel = [target.provinceName, target.districtName, target.neighborhoodName]
          .filter(Boolean)
          .join(' ')
          .normalize('NFKC')
          .toLowerCase();
        return combinedLabel.includes(normalizedQuery);
      });
    }

    return true;
  }
}
