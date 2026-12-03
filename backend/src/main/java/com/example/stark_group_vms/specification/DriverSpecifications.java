package com.example.stark_group_vms.specification;

import com.example.stark_group_vms.dto.DriverFilter;
import com.example.stark_group_vms.entity.Driver;
import jakarta.persistence.criteria.Expression;
import jakarta.persistence.criteria.Predicate;
import org.springframework.data.jpa.domain.Specification;

import java.util.ArrayList;
import java.util.List;

/** The driver counterpart of {@link VehicleSpecifications}. */
public final class DriverSpecifications {

    private static final List<String> SEARCHABLE_FIELDS =
            List.of("fullName", "phone", "licenceNumber", "nationalId", "email");

    private DriverSpecifications() {
    }

    public static Specification<Driver> matching(DriverFilter filter) {
        return (root, query, builder) -> {
            List<Predicate> predicates = new ArrayList<>();

            String search = normalize(filter.search());
            if (search != null) {
                String pattern = "%" + search + "%";
                List<Predicate> anyField = new ArrayList<>();
                for (String field : SEARCHABLE_FIELDS) {
                    Expression<String> column = root.get(field);
                    anyField.add(builder.like(builder.lower(column), pattern));
                }
                predicates.add(builder.or(anyField.toArray(new Predicate[0])));
            }

            if (filter.status() != null) {
                predicates.add(builder.equal(root.get("status"), filter.status()));
            }

            return builder.and(predicates.toArray(new Predicate[0]));
        };
    }

    private static String normalize(String search) {
        if (search == null || search.isBlank()) {
            return null;
        }
        return search.trim().toLowerCase();
    }
}
